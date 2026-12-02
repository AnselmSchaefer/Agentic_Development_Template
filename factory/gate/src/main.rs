//! Sorts a change into class A, B or C by the rules in policy.toml, and names the files a strong model must review.
//! Usage: gate <policy.toml> <repo> <base> <head>. It reads code and never runs it.
//! The last line printed is the class; lines starting with `REVIEW` come from path rules with `review = "..."`.
use proc_macro2::{TokenStream, TokenTree};
use quote::ToTokens;
use serde::Deserialize;
use std::{collections::{BTreeMap, BTreeSet}, process::Command};
use syn::{Attribute, ImplItem, Item, ItemImpl};

#[derive(Deserialize, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Debug)]
enum Class { A, B, C }

// Unknown keys are an error (so the gate prints C): a typo like `code-only` or `clas` must not silently drop a rule.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Policy {
    default: Class, new_tests_only: Class, app_code: Class, saved_types: Class, existing_tests: Class,
    #[serde(default)] path: Vec<PathRule>,
}

/// `review` names who must review a matching file (e.g. "opus"); the gate prints a `REVIEW <who>` line for it.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct PathRule { class: Class, #[serde(default)] code_only: bool, paths: Vec<String>, why: String, #[serde(default)] review: Option<String> }

/// `dir/` matches the whole tree below it; a pattern without `/` matches the file name in any directory;
/// `*` matches within one path segment and `**` across segments. Anything else must match exactly.
fn matches(pat: &str, path: &str) -> bool {
    if let Some(dir) = pat.strip_suffix('/') { return glob(&format!("{dir}/**"), path); }
    if !pat.contains('/') { return glob(pat, path.rsplit('/').next().unwrap_or(path)); }
    glob(pat, path)
}

fn glob(pat: &str, s: &str) -> bool {
    fn go(p: &[u8], s: &[u8]) -> bool {
        match p {
            [] => s.is_empty(),
            [b'*', b'*', rest @ ..] => {
                if rest.is_empty() { return true; }
                let rest = rest.strip_prefix(b"/").unwrap_or(rest);
                (0..=s.len()).filter(|&i| i == 0 || s[i - 1] == b'/').any(|i| go(rest, &s[i..]))
            }
            [b'*', rest @ ..] => (0..=s.len()).take_while(|&i| i == 0 || s[i - 1] != b'/').any(|i| go(rest, &s[i..])),
            [c, rest @ ..] => s.first() == Some(c) && go(rest, &s[1..]),
        }
    }
    go(pat.as_bytes(), s.as_bytes())
}

type Counts = BTreeMap<String, usize>;

/// A source file taken apart: app code, saved types and test items, as tokens (so layout and comments do not count).
#[derive(Default)]
struct Parts { app: String, saved: Counts, tests: Counts, plain_tests: Counts }

fn is_cfg_test(a: &Attribute) -> bool { a.to_token_stream().to_string().replace(' ', "") == "#[cfg(test)]" }

fn attrs(item: &Item) -> &[Attribute] {
    match item {
        Item::Mod(i) => &i.attrs, Item::Fn(i) => &i.attrs, Item::Struct(i) => &i.attrs, Item::Enum(i) => &i.attrs,
        Item::Impl(i) => &i.attrs, Item::Use(i) => &i.attrs, Item::Const(i) => &i.attrs, Item::Static(i) => &i.attrs,
        Item::Type(i) => &i.attrs, Item::Trait(i) => &i.attrs, Item::Macro(i) => &i.attrs, _ => &[],
    }
}

type Names = BTreeSet<String>;

/// What the saved file depends on, by name, over the whole repo: the serde types, and the functions and
/// constants that decide what they save or what they are when an old file says nothing.
#[derive(Default)]
struct Saved { types: Names, helpers: Names }

fn mentions_serde(t: impl ToTokens) -> bool {
    let s = t.to_token_stream().to_string();
    s.contains("Serialize") || s.contains("Deserialize") || s.contains("serde")
}

fn words(t: TokenStream, out: &mut Names) {
    for tt in t {
        match tt {
            TokenTree::Ident(i) => { out.insert(i.to_string()); }
            TokenTree::Group(g) => words(g.stream(), out),
            _ => {}
        }
    }
}

/// The last part of each path in quotes: `is_usual` of "crate::numbers::Numbering::is_usual".
fn quoted(t: TokenStream, out: &mut Names) {
    for tt in t {
        match tt {
            TokenTree::Literal(l) => {
                if let Ok(s) = syn::parse_str::<syn::LitStr>(&l.to_string()) {
                    out.insert(s.value().rsplit("::").next().unwrap_or_default().to_owned());
                }
            }
            TokenTree::Group(g) => quoted(g.stream(), out),
            _ => {}
        }
    }
}

fn type_name(i: &ItemImpl) -> String {
    match &*i.self_ty { syn::Type::Path(p) => p.path.segments.last().map_or(String::new(), |s| s.ident.to_string()), _ => String::new() }
}

/// Traits that decide what a value starts as, or how it goes in and out of a file.
fn shapes_saving(i: &ItemImpl) -> bool {
    i.trait_.as_ref().is_some_and(|(_, p, _)| {
        mentions_serde(p) || p.segments.last().is_some_and(|s| ["Default", "From", "TryFrom", "Into", "TryInto"].iter().any(|t| s.ident == t))
    })
}

/// Functions and constants that can be helpers, each with the words in it.
fn units(items: &[Item], types: &Names, out: &mut Vec<(String, Names)>) {
    let mut unit = |name: &syn::Ident, t: TokenStream| { let mut w = Names::new(); words(t, &mut w); out.push((name.to_string(), w)); };
    let mut inner = Vec::new();
    for item in items.iter().filter(|i| !attrs(i).iter().any(is_cfg_test)) {
        match item {
            Item::Fn(f) => unit(&f.sig.ident, f.to_token_stream()),
            Item::Const(c) => unit(&c.ident, c.to_token_stream()),
            Item::Static(c) => unit(&c.ident, c.to_token_stream()),
            Item::Impl(i) if i.trait_.is_none() && types.contains(&type_name(i)) => for x in &i.items {
                match x {
                    ImplItem::Fn(f) => unit(&f.sig.ident, f.to_token_stream()),
                    ImplItem::Const(c) => unit(&c.ident, c.to_token_stream()),
                    _ => {}
                }
            },
            Item::Mod(m) => if let Some((_, i)) = &m.content { inner.push(i) },
            _ => {}
        }
    }
    for i in inner { units(i, types, out); }
}

fn walk(items: &[Item], f: &mut impl FnMut(&Item)) {
    for item in items.iter().filter(|i| !attrs(i).iter().any(is_cfg_test)) {
        f(item);
        if let Item::Mod(m) = item && let Some((_, inner)) = &m.content { walk(inner, f); }
    }
}

impl Saved {
    fn learn(&mut self, files: &[syn::File]) {
        for f in files {
            walk(&f.items, &mut |i| match i {
                Item::Struct(syn::ItemStruct { ident, attrs, .. }) | Item::Enum(syn::ItemEnum { ident, attrs, .. })
                    if attrs.iter().any(mentions_serde) =>
                {
                    self.types.insert(ident.to_string());
                    quoted(i.to_token_stream(), &mut self.helpers);
                }
                Item::Impl(m) if m.trait_.as_ref().is_some_and(|(_, p, _)| mentions_serde(p)) => { self.types.insert(type_name(m)); }
                _ => {}
            });
        }
        for f in files {
            walk(&f.items, &mut |i| if let Item::Impl(m) = i && shapes_saving(m) && self.types.contains(&type_name(m)) {
                words(m.to_token_stream(), &mut self.helpers);
            });
        }
        let mut all = Vec::new();
        for f in files { units(&f.items, &self.types, &mut all); }
        // A helper's helpers count too.
        loop {
            let before = self.helpers.len();
            for (name, w) in &all { if self.helpers.contains(name) { self.helpers.extend(w.iter().cloned()); } }
            if self.helpers.len() == before { break; }
        }
    }

    /// The parts of an item that saving depends on.
    fn parts(&self, item: &Item) -> Vec<String> {
        let whole = |yes: bool| if yes { vec![item.to_token_stream().to_string()] } else { vec![] };
        match item {
            Item::Struct(_) | Item::Enum(_) => whole(attrs(item).iter().any(mentions_serde)),
            Item::Fn(f) => whole(self.helpers.contains(&f.sig.ident.to_string())),
            Item::Const(c) => whole(self.helpers.contains(&c.ident.to_string())),
            Item::Static(c) => whole(self.helpers.contains(&c.ident.to_string())),
            Item::Impl(i) if !self.types.contains(&type_name(i)) => whole(i.trait_.as_ref().is_some_and(|(_, p, _)| mentions_serde(p))),
            Item::Impl(i) if i.trait_.is_some() => whole(shapes_saving(i)),
            Item::Impl(i) => i.items.iter().filter_map(|x| match x {
                ImplItem::Fn(f) if self.helpers.contains(&f.sig.ident.to_string()) => Some(f.to_token_stream().to_string()),
                ImplItem::Const(c) if self.helpers.contains(&c.ident.to_string()) => Some(c.to_token_stream().to_string()),
                _ => None,
            }).collect(),
            _ => vec![],
        }
    }
}

fn add_tests(at: &str, item: &Item, parts: &mut Parts) {
    if let Item::Mod(m) = item && let Some((_, items)) = &m.content {
        let at = format!("{at}::{}", m.ident);
        let head = m.attrs.iter().map(|a| a.to_token_stream().to_string()).collect::<String>();
        *parts.tests.entry(format!("{at} mod {head}")).or_default() += 1;
        return items.iter().for_each(|i| add_tests(&at, i, parts));
    }
    let key = format!("{at} {}", item.to_token_stream());
    // Only a plain `#[test] fn` may be added freely. A new helper or macro could change what older tests check.
    if let Item::Fn(f) = item
        && f.attrs.iter().any(|a| a.path().is_ident("test"))
        && f.attrs.iter().all(|a| a.path().is_ident("test") || a.path().is_ident("doc"))
    { *parts.plain_tests.entry(key.clone()).or_default() += 1; }
    *parts.tests.entry(key).or_default() += 1;
}

fn strip(saved: &Saved, at: &str, items: Vec<Item>, parts: &mut Parts) -> Vec<Item> {
    let mut kept = Vec::new();
    for mut item in items {
        if attrs(&item).iter().any(is_cfg_test) { add_tests(at, &item, parts); continue; }
        for part in saved.parts(&item) { *parts.saved.entry(format!("{at} {part}")).or_default() += 1; }
        if let Item::Mod(m) = &mut item && let Some((_, inner)) = &mut m.content {
            *inner = strip(saved, &format!("{at}::{}", m.ident), std::mem::take(inner), parts);
        }
        kept.push(item);
    }
    kept
}

fn take_apart(saved: &Saved, src: &str) -> syn::Result<Parts> {
    let mut file = syn::parse_file(src)?;
    let mut parts = Parts::default();
    file.items = strip(saved, "", std::mem::take(&mut file.items), &mut parts);
    parts.app = file.to_token_stream().to_string();
    Ok(parts)
}

fn judge_source(p: &Policy, saved: &Saved, old: &str, new: &str) -> Vec<(Class, String)> {
    let (Ok(o), Ok(n)) = (take_apart(saved, old), take_apart(saved, new)) else { return vec![(Class::C, "does not parse".into())] };
    let mut out = Vec::new();
    if o.saved != n.saved { out.push((p.saved_types, "a saved type, its defaults or a helper of theirs changed".into())); }
    if o.app != n.app { out.push((p.app_code, "app code changed".into())); }
    if o.tests.iter().any(|(k, c)| n.tests.get(k).unwrap_or(&0) < c) {
        out.push((p.existing_tests, "an existing test or test helper changed or was removed".into()));
    }
    let added: Vec<_> = n.tests.iter().filter(|(k, c)| o.tests.get(*k).unwrap_or(&0) < c).collect();
    if added.iter().any(|(k, _)| !n.plain_tests.contains_key(*k)) {
        out.push((p.existing_tests, "test code other than a plain new #[test] was added".into()));
    }
    if out.is_empty() {
        out.push(if added.is_empty() { (p.default, "only comments or layout changed".into()) }
                 else { (p.new_tests_only, format!("{} new test(s), nothing else", added.len())) });
    }
    out
}

fn git(repo: &str, args: &[&str]) -> Result<String, String> {
    let out = Command::new("git").arg("-C").arg(repo).args(args).output().map_err(|e| e.to_string())?;
    if !out.status.success() { return Err(String::from_utf8_lossy(&out.stderr).into_owned()); }
    String::from_utf8(out.stdout).map_err(|e| e.to_string())
}

/// The ordinary Rust files under src/ at a revision.
fn sources(repo: &str, rev: &str) -> Result<BTreeMap<String, String>, String> {
    let mut out = BTreeMap::new();
    for line in git(repo, &["ls-tree", "-r", "-z", rev, "--", "src"])?.split('\0').filter(|l| !l.is_empty()) {
        let (meta, path) = line.split_once('\t').ok_or("could not list the files")?;
        if meta.starts_with("100") && path.ends_with(".rs") {
            out.insert(path.to_owned(), git(repo, &["show", "--no-textconv", &format!("{rev}:{path}")])?);
        }
    }
    Ok(out)
}

fn run() -> Result<Class, String> {
    let a: Vec<String> = std::env::args().collect();
    let [_, policy, repo, base, head] = &a[..] else { return Err("usage: gate <policy.toml> <repo> <base> <head>".into()) };
    let p: Policy = toml::from_str(&std::fs::read_to_string(policy).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
    let raw = git(repo, &["diff-tree", "-r", "-z", "--no-renames", "--no-commit-id", base, head])?;
    let fields: Vec<&str> = raw.split('\0').filter(|s| !s.is_empty()).collect();
    if fields.is_empty() { return Err("nothing changed".into()); }
    let (before, after) = (sources(repo, base)?, sources(repo, head)?);
    let mut saved = Saved::default();
    for side in [&before, &after] {
        let files = side.iter().map(|(n, s)| syn::parse_file(s).map_err(|e| format!("{n} does not parse: {e}"))).collect::<Result<Vec<_>, _>>()?;
        saved.learn(&files);
    }
    if std::env::var_os("GATE_EXPLAIN").is_some() {
        println!("  saved types: {:?}", saved.types);
    }
    let mut worst = Class::A;
    let mut reviews = 0;
    for pair in fields.chunks(2) {
        let [meta, path] = pair else { return Err("could not read the diff".into()) };
        let m: Vec<&str> = meta.trim_start_matches(':').split(' ').collect();
        let [old_mode, new_mode, _, _, status] = m[..] else { return Err("could not read the diff".into()) };
        let path = *path;
        // Every matching rule applies (the strictest wins), so a narrower C rule cannot be shadowed by an earlier B one.
        let rules: Vec<&PathRule> = p.path.iter().filter(|r| r.paths.iter().any(|x| matches(x, path))).collect();
        let plain = status == "M" && old_mode == "100644" && new_mode == "100644";
        let source = path.starts_with("src/") && path.ends_with(".rs");
        // A code_only rule leaves a plain edit of a source file to the source rules (so new tests stay class A)
        // and applies as soon as anything other than new tests changed. On a file the gate cannot parse it always applies.
        let deferred = |r: &&&PathRule| r.code_only && plain && source;
        let rule = |r: &PathRule| (r.class, r.why.clone(), r.review.clone());
        let mut found: Vec<(Class, String, Option<String>)> = rules.iter().filter(|r| !deferred(r)).map(|r| rule(r)).collect();
        let special = |m: &str| m == "120000" || m == "160000";
        if special(old_mode) || special(new_mode) { found.push((Class::C, "a link or submodule, not a plain file".into(), None)); }
        if source {
            // A file added, removed or turned into a link is judged as if it had been empty on that side.
            let side = |m: &BTreeMap<String, String>| m.get(path).cloned().unwrap_or_default();
            let mut f: Vec<_> = judge_source(&p, &saved, &side(&before), &side(&after)).into_iter().map(|(c, w)| (c, w, None)).collect();
            if !plain { f.push((p.default, "file added, removed or of an unusual kind".into(), None)); }
            if f.iter().any(|(c, _, _)| *c != p.new_tests_only) { f.extend(rules.iter().filter(|r| deferred(r)).map(|r| rule(r))); }
            found.extend(f);
        } else if found.is_empty() {
            found.push((p.default, "added, removed, or not a kind of file the gate knows".into(), None));
        }
        for (c, why, review) in found {
            println!("  {c:?}  {path}: {why}");
            if let Some(who) = review { println!("  REVIEW {who}  {path}: {why}"); reviews += 1; }
            worst = worst.max(c);
        }
    }
    if reviews > 0 { println!("  {reviews} review line(s) above: those files need that reviewer, whoever wrote the change"); }
    Ok(worst)
}

fn main() {
    match run() {
        Ok(c) => println!("{c:?}"),
        Err(e) => { eprintln!("gate: {e}"); println!("C"); std::process::exit(1); } // unsure means: hands off
    }
}

#[cfg(test)]
mod tests {
    use super::matches;

    #[test]
    fn a_directory_rule_matches_everything_below_it() {
        assert!(matches(".github/", ".github/workflows/ci.yml"));
        assert!(matches("src/auth/", "src/auth/token.rs"));
        assert!(!matches("src/auth/", "src/auth.rs"));
    }

    #[test]
    fn a_name_without_slash_matches_in_any_directory() {
        assert!(matches("*.pem", "tests/data/root.pem"));
        assert!(matches("Cargo.toml", "crates/x/Cargo.toml"));
        assert!(!matches("*.pem", "src/a.pem.txt"));
    }

    #[test]
    fn a_star_stays_within_one_segment_and_two_stars_cross_them() {
        assert!(matches("src/*.rs", "src/main.rs"));
        assert!(!matches("src/*.rs", "src/a/b.rs"));
        assert!(matches("src/**/secret*.rs", "src/a/b/secret_store.rs"));
        assert!(matches("src/**/secret*.rs", "src/secret.rs"));
    }

    #[test]
    fn a_plain_path_must_match_exactly() {
        assert!(matches("src/fileio.rs", "src/fileio.rs"));
        assert!(!matches("src/fileio.rs", "src/fileio.rs.bak"));
        assert!(!matches("src/fileio.rs", "x/src/fileio.rs"));
    }
}
