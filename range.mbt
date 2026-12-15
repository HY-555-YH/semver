///|
/// The comparison operators supported in a range expression.
/// Package-private: an implementation detail of range parsing,
/// not part of the public API.
priv enum RangeOp {
  Exact
  Greater
  GreaterEq
  Less
  LessEq
  Caret
  Tilde
}

///|
/// Split a range string into its operator and version operand.
/// Returns the operand text plus the operator.
fn split_range(range : String) -> (RangeOp, String) {
  let t = range.trim().to_owned()
  if t.has_prefix(">=") {
    (GreaterEq, t[2:].trim().to_owned())
  } else if t.has_prefix("<=") {
    (LessEq, t[2:].trim().to_owned())
  } else if t.has_prefix(">") {
    (Greater, t[1:].trim().to_owned())
  } else if t.has_prefix("<") {
    (Less, t[1:].trim().to_owned())
  } else if t.has_prefix("^") {
    (Caret, t[1:].trim().to_owned())
  } else if t.has_prefix("~") {
    (Tilde, t[1:].trim().to_owned())
  } else if t.has_prefix("=") {
    (Exact, t[1:].trim().to_owned())
  } else {
    (Exact, t)
  }
}

///|
/// Exclusive upper bound for a caret range, following npm semver:
/// `^1.2.3` := `>=1.2.3 <2.0.0-0`, `^0.2.3` := `>=0.2.3 <0.3.0-0`,
/// `^0.0.3` := `>=0.0.3 <0.0.4-0` (bounds are compared in their
/// `-0` form; see `exclusive_upper`).
fn caret_upper_bound(base : Version) -> Version {
  if base.major > 0 {
    Version::new(base.major + 1, 0, 0)
  } else if base.minor > 0 {
    Version::new(0, base.minor + 1, 0)
  } else {
    Version::new(0, 0, base.patch + 1)
  }
}

///|
/// Exclusive upper bound for a tilde range:
/// `~1.2.3` := `>=1.2.3 <1.3.0-0` (bound compared in its `-0`
/// form; see `exclusive_upper`).
fn tilde_upper_bound(base : Version) -> Version {
  Version::new(base.major, base.minor + 1, 0)
}

///|
/// True for a wildcard version component: `x`, `X` or `*`.
fn is_wildcard_part(part : String) -> Bool {
  part == "x" || part == "X" || part == "*"
}

///|
/// Parse a range operand, which may be a full version (`1.2.3`,
/// optionally with prerelease/build) or a partial version: one to
/// three dot-separated components where trailing components may be
/// omitted or wildcards (`1`, `1.2`, `1.x`, `1.2.*`).
///
/// Returns the operand filled out to a full version (missing or
/// wildcard components become 0) together with the number of
/// leading numeric components actually specified (0 to 3). A
/// numeric component after a wildcard is an error.
fn parse_partial_operand(text : String) -> Result[(Version, Int32), String] {
  // Range operands (unlike `Version::parse`, which stays
  // strict) tolerate one leading `v`, as npm ranges do
  // (`^v1.2.3`, `v1.2 - v2.0.0`): strip it before anything
  // else. npm's lexer is case-sensitive here — an uppercase
  // `V` is not stripped and makes the operand malformed.
  let body = if text.length() > 1 && text.has_prefix("v") {
    text[1:].to_owned()
  } else {
    text
  }
  // Anything carrying prerelease or build metadata must be a
  // full, strictly valid version.
  let mut has_meta = false
  for c in body {
    if c == '-' || c == '+' {
      has_meta = true
    }
  }
  if has_meta {
    return match Version::parse(body) {
      Ok(v) => Ok((v, 3))
      Err(e) => Err(e)
    }
  }
  let views = body.split(".").to_array()
  if views.length() > 3 {
    return Err("too many components in version '\{body}'")
  }
  let names = ["major", "minor", "patch"]
  let numbers : Array[Int32] = [0, 0, 0]
  let mut specified = 0
  let mut seen_wildcard = false
  for i = 0; i < views.length(); i = i + 1 {
    let part = views[i].to_owned()
    if is_wildcard_part(part) {
      seen_wildcard = true
    } else {
      if seen_wildcard {
        return Err("numeric component after wildcard in version '\{body}'")
      }
      if part.is_empty() {
        return Err("empty component in version '\{body}'")
      }
      match parse_number(part, names[i]) {
        Err(e) => return Err(e)
        Ok(n) => {
          numbers[i] = n
          specified = i + 1
        }
      }
    }
  }
  Ok((Version::new(numbers[0], numbers[1], numbers[2]), specified))
}

///|
/// Exclusive upper bound of the set a partial version stands for:
/// `1.2` / `1.2.x` covers everything below `1.3.0`, and `1` / `1.x`
/// everything below `2.0.0`. Only meaningful for `specified` 1 or 2.
/// When the bound is used exclusively (`<`), it is compared in its
/// `-0` form (see `exclusive_upper`); the `>1.2` desugar compares
/// against the plain bound with `>=`, exactly as npm writes it.
fn partial_upper_bound(base : Version, specified : Int32) -> Version {
  if specified == 1 {
    Version::new(base.major + 1, 0, 0)
  } else {
    Version::new(base.major, base.minor + 1, 0)
  }
}

///|
/// Exclusive upper bound for a caret range over a partial version,
/// following npm's caret table (node-semver README, "Caret
/// Ranges"): `^1.2` := `>=1.2.0 <2.0.0`,
/// `^0.2` := `>=0.2.0 <0.3.0`, `^0.x` := `>=0.0.0 <1.0.0`, and
/// `^0.0.x` / `^0.0` := `>=0.0.0 <0.1.0` — a missing patch stays
/// flexible even when major and minor are both 0, so with the
/// minor specified as 0 the cap is the next minor, not 1.0.0.
fn caret_upper_bound_partial(base : Version, specified : Int32) -> Version {
  if base.major > 0 {
    Version::new(base.major + 1, 0, 0)
  } else if specified == 1 {
    // Only the major was specified (`^0`, `^0.x`): cap at 1.0.0.
    Version::new(1, 0, 0)
  } else if base.minor > 0 {
    Version::new(0, base.minor + 1, 0)
  } else {
    // Major and minor both specified and both zero (`^0.0`,
    // `^0.0.x`): cap at 0.1.0 per the npm caret table.
    Version::new(0, 1, 0)
  }
}

///|
/// The npm `-0` form of an exclusive upper bound. node-semver
/// writes every desugared exclusive bound with a `-0` prerelease
/// (`^1.2.3` := `>=1.2.3 <2.0.0-0`), because a prerelease of the
/// bound version precedes the bound itself (`2.0.0-alpha.1` <
/// `2.0.0`) and would otherwise slip under a plain `<2.0.0`.
/// Comparisons against an exclusive upper bound must use this
/// form; bounds compared with `>=` (the `>1.2` desugar,
/// `>=1.3.0`) keep the plain version, exactly as npm writes them.
fn exclusive_upper(bound : Version) -> Version {
  Version::new(bound.major, bound.minor, bound.patch, prerelease=["0"])
}

///|
/// One compiled comparator: an operator plus its operand, the
/// operand already filled out to a full version together with
/// the number of leading numeric components that were actually
/// specified (see `parse_partial_operand`). `specified` is 1–3;
/// all-wildcard operands are dropped at parse time instead.
priv struct RangeComparator {
  op : RangeOp
  base : Version
  specified : Int32
}

///|
/// One `||` branch of a compiled range.
enum RangeBranch {
  /// Every comparator must hold; an empty set matches anything
  /// (an empty or all-wildcard branch).
  AndSet(Array[RangeComparator])
  /// A hyphen range `low - high`: `low` / `high` are the
  /// filled-out endpoints and `low_specified` / `high_specified`
  /// how much of each was actually written (a partial end covers
  /// its whole window; a wildcard low end imposes no lower bound
  /// at all, as in npm's `* - 2.0.0` := `<=2.0.0`).
  Hyphen(Version, Int32, Version, Int32)
  /// A single precedence interval produced by range algebra
  /// (see `algebra.mbt`): lower bound and whether it is
  /// inclusive, upper bound and whether it is inclusive;
  /// `None` means unbounded on that side. Never produced by
  /// parsing text.
  Interval(Version?, Bool, Version?, Bool)
}

///|
/// A range expression parsed once into a reusable form. Parse
/// with `Range::parse`, then test any number of versions with
/// `Range::matches` — cheaper and clearer than re-parsing the
/// expression for every version via `Version::satisfies`.
pub struct Range {
  branches : Array[RangeBranch]
}

///|
/// Compile one comparator token such as `>=1.2.3`, `^0.2.3` or
/// `1.2.x`. Returns `None` when the operand is all wildcards
/// (`*`, `>=*`, …): such a comparator imposes no constraint —
/// except that `>` / `<` with a wildcard operand are malformed,
/// since they would exclude everything or nothing at all.
fn parse_comparator(token : String) -> Result[RangeComparator?, String] {
  let (op, operand) = split_range(token)
  let (base, specified) = match parse_partial_operand(operand) {
    Err(e) => return Err("invalid range '\{token}': \{e}")
    Ok(pair) => pair
  }
  if specified == 0 {
    return match op {
      Greater | Less =>
        Err("invalid range '\{token}': operator needs a version")
      _ => Ok(None)
    }
  }
  Ok(Some({ op, base, specified, }))
}

///|
/// Compile one `||` branch: a hyphen range or a
/// whitespace-separated AND set of comparators.
fn parse_range_branch(branch : String) -> Result[RangeBranch, String] {
  let trimmed = branch.trim().to_owned()
  if trimmed.is_empty() || trimmed == "*" || trimmed == "x" || trimmed == "X" {
    return Ok(AndSet([]))
  }
  let tokens = split_whitespace(trimmed)
  // A hyphen range is the only form containing a bare `-`
  // token: the separator is a hyphen with whitespace on both
  // sides (spaces or tabs), so hyphens inside prerelease
  // identifiers never trigger it.
  let mut hyphen_at = -1
  for i = 0; i < tokens.length(); i = i + 1 {
    if tokens[i] == "-" {
      if hyphen_at >= 0 {
        return Err(
          "invalid hyphen range '\{trimmed}': expected exactly two versions",
        )
      }
      hyphen_at = i
    }
  }
  if hyphen_at >= 0 {
    if tokens.length() != 3 || hyphen_at != 1 {
      return Err(
        "invalid hyphen range '\{trimmed}': expected exactly two versions",
      )
    }
    let (low, low_specified) = match parse_partial_operand(tokens[0]) {
      Err(e) => return Err("invalid hyphen range '\{trimmed}': \{e}")
      Ok(pair) => pair
    }
    let (high, high_specified) = match parse_partial_operand(tokens[2]) {
      Err(e) => return Err("invalid hyphen range '\{trimmed}': \{e}")
      Ok(pair) => pair
    }
    return Ok(Hyphen(low, low_specified, high, high_specified))
  }
  // Otherwise the branch is a whitespace-separated AND set of
  // comparators (a single comparator is a one-element set).
  let comparators : Array[RangeComparator] = []
  let mut i = 0
  while i < tokens.length() {
    let token = tokens[i]
    i = i + 1
    if token == "*" || token == "x" || token == "X" {
      continue
    }
    // Re-attach an operand that whitespace split off its
    // operator (`>= 1.0.0`, `^ 1.2.3`, tabs included).
    let effective = if is_bare_operator(token) {
      if i >= tokens.length() {
        return Err(
          "invalid range '\{trimmed}': operator '\{token}' needs a version",
        )
      }
      let merged = token + tokens[i]
      i = i + 1
      merged
    } else {
      token
    }
    match parse_comparator(effective) {
      Err(e) => return Err(e)
      Ok(Some(comp)) => comparators.push(comp)
      Ok(None) => ()
    }
  }
  Ok(AndSet(comparators))
}

///|
/// Test a version against one compiled comparator.
fn comparator_matches(
  version : Version,
  comp : RangeComparator,
  include_prerelease : Bool,
) -> Bool {
  let base = comp.base
  let specified = comp.specified
  let cmp = version.compare(base)
  if specified == 3 {
    return match comp.op {
      Exact => cmp == 0
      Greater => cmp > 0
      GreaterEq => cmp >= 0
      Less => cmp < 0
      LessEq => cmp <= 0
      Caret =>
        cmp >= 0 &&
        version.compare(exclusive_upper(caret_upper_bound(base))) < 0
      Tilde =>
        cmp >= 0 &&
        version.compare(exclusive_upper(tilde_upper_bound(base))) < 0
    }
  }
  // Partial operand: npm desugars it into a [base, upper) window
  // for exact/tilde, and shifts the comparison point for the
  // inequality operators (`>1.2` := `>=1.3.0`, `<=1.2` :=
  // `<1.3.0-0`, `<1.2` := `<1.2.0-0`). Exclusive bounds are
  // compared in their `-0` form (see `exclusive_upper`); the
  // `>=` lower bounds keep the plain version in default mode,
  // but with `include_prerelease` npm writes them in `-0` form
  // too (`>=1.2` := `>=1.2.0-0`, `>1.2` := `>=1.3.0-0`), so a
  // prerelease of the bound is not stranded between `<1.2`
  // and `>=1.2`.
  let upper = partial_upper_bound(base, specified)
  let lower_cmp = if include_prerelease {
    version.compare(exclusive_upper(base))
  } else {
    cmp
  }
  let lower_upper = if include_prerelease {
    exclusive_upper(upper)
  } else {
    upper
  }
  match comp.op {
    Exact => lower_cmp >= 0 && version.compare(exclusive_upper(upper)) < 0
    Greater => version.compare(lower_upper) >= 0
    GreaterEq => lower_cmp >= 0
    Less => version.compare(exclusive_upper(base)) < 0
    LessEq => version.compare(exclusive_upper(upper)) < 0
    Caret =>
      lower_cmp >= 0 &&
      version.compare(
        exclusive_upper(caret_upper_bound_partial(base, specified)),
      ) <
      0
    Tilde => lower_cmp >= 0 && version.compare(exclusive_upper(upper)) < 0
  }
}

///|
/// The core versions (`major.minor.patch` tuples) of a branch's
/// operands that carry a prerelease. npm's prerelease gating
/// consults exactly these: a prerelease version may match a
/// branch only when the branch itself names a prerelease of
/// the same core version (e.g. `>=1.2.3-alpha` admits
/// `1.2.3-beta` but not `1.2.4-alpha`).
fn branch_prerelease_tuples(
  branch : RangeBranch,
) -> Array[(Int32, Int32, Int32)] {
  let out : Array[(Int32, Int32, Int32)] = []
  match branch {
    AndSet(comparators) =>
      for comp in comparators {
        if comp.base.is_prerelease() {
          out.push((comp.base.major, comp.base.minor, comp.base.patch))
        }
      }
    Hyphen(low, _, high, _) => {
      if low.is_prerelease() {
        out.push((low.major, low.minor, low.patch))
      }
      if high.is_prerelease() {
        out.push((high.major, high.minor, high.patch))
      }
    }
    Interval(_, _, _, _) => ()
  }
  out
}

///|
/// Test a version against one compiled branch. When
/// `include_prerelease` is false (the npm default), prerelease
/// gating applies on top of the plain comparisons: a version
/// with a prerelease matches the branch only when the branch
/// names a prerelease of the same core version (see
/// `branch_prerelease_tuples`). Release versions, and
/// `include_prerelease=true`, skip the gate entirely.
fn branch_matches(
  version : Version,
  branch : RangeBranch,
  include_prerelease : Bool,
) -> Bool {
  let raw = match branch {
    AndSet(comparators) => {
      let mut ok = true
      for comp in comparators {
        if !comparator_matches(version, comp, include_prerelease) {
          ok = false
          break
        }
      }
      ok
    }
    Hyphen(low, low_specified, high, high_specified) => {
      // A wildcard low end (`* - 2.0.0`) imposes no lower bound
      // at all: npm desugars it away, leaving just `<=2.0.0`.
      // A partial low end takes the `-0` form under
      // `include_prerelease`, like the comparators' lower
      // bounds (see `comparator_matches`).
      let low_bound = if include_prerelease && low_specified < 3 {
        exclusive_upper(low)
      } else {
        low
      }
      if low_specified > 0 && version.compare(low_bound) < 0 {
        false
      } else if high_specified == 0 {
        true
      } else if high_specified == 3 {
        version.compare(high) <= 0
      } else {
        version.compare(
          exclusive_upper(partial_upper_bound(high, high_specified)),
        ) <
        0
      }
    }
    Interval(lo, lo_incl, hi, hi_incl) => {
      let above_lo = match lo {
        None => true
        Some(bound) =>
          if lo_incl {
            version.compare(bound) >= 0
          } else {
            version.compare(bound) > 0
          }
      }
      let below_hi = match hi {
        None => true
        Some(bound) =>
          if hi_incl {
            version.compare(bound) <= 0
          } else {
            version.compare(bound) < 0
          }
      }
      above_lo && below_hi
    }
  }
  if !raw || include_prerelease || !version.is_prerelease() {
    return raw
  }
  for (major, minor, patch) in branch_prerelease_tuples(branch) {
    if major == version.major &&
      minor == version.minor &&
      patch == version.patch {
      return true
    }
  }
  false
}

///|
/// Parse a range expression into a reusable `Range`. Accepts
/// everything `Version::satisfies` accepts and validates the
/// whole expression up front: any malformed comparator or
/// branch makes the whole parse fail with `Err(reason)`.
pub fn Range::parse(input : String) -> Result[Range, String] {
  let branches : Array[RangeBranch] = []
  for view in input.split("||").to_array() {
    match parse_range_branch(view.to_owned()) {
      Err(e) => return Err(e)
      Ok(branch) => branches.push(branch)
    }
  }
  Ok({ branches, })
}

///|
/// Test a version against this compiled range: it matches when
/// at least one `||` branch matches. `include_prerelease`
/// (default false) turns off npm's prerelease gating; see
/// `Version::satisfies` for the rule.
pub fn Range::matches(
  self : Range,
  version : Version,
  include_prerelease~ : Bool = false,
) -> Bool {
  for branch in self.branches {
    if branch_matches(version, branch, include_prerelease) {
      return true
    }
  }
  false
}

///|
/// Split a string on runs of whitespace (space, tab, CR, LF),
/// dropping the empty pieces.
fn split_whitespace(text : String) -> Array[String] {
  let out : Array[String] = []
  let mut current = StringBuilder()
  let mut has_current = false
  for c in text {
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      if has_current {
        out.push(current.to_string())
        current = StringBuilder()
        has_current = false
      }
    } else {
      current.write_char(c)
      has_current = true
    }
  }
  if has_current {
    out.push(current.to_string())
  }
  out
}

///|
/// True for a token that is only an operator (`>=`, `^`, …) with
/// no version attached. npm tolerates whitespace between an
/// operator and its version (`>= 1.0.0`), which tokenization
/// splits into such a bare operator plus a separate operand.
fn is_bare_operator(token : String) -> Bool {
  token == ">" ||
  token == ">=" ||
  token == "<" ||
  token == "<=" ||
  token == "=" ||
  token == "^" ||
  token == "~"
}

///|
/// Check whether this version satisfies a range expression.
///
/// Supported forms (semantics follow npm semver):
///
/// - a single comparator: an exact version, `=`, `>`, `>=`, `<`,
///   `<=`, `^` (caret) or `~` (tilde), with optional whitespace
///   between the operator and the version (`>= 1.0.0`);
/// - partial and wildcard operands: `1`, `1.2`, `1.x`, `1.2.*`
///   (`1.2` := `>=1.2.0 <1.3.0`, `1` := `>=1.0.0 <2.0.0`), also
///   after `^` / `~` and the inequality operators;
/// - a leading `v` on any version operand (`v1.2.3`, `^v1.2.3`,
///   `v1.2 - v2.0.0`), as npm ranges tolerate — `Version::parse`
///   itself stays strict;
/// - the wildcard `*` / `x` / empty string, which matches anything;
/// - a whitespace-separated AND set of comparators, e.g.
///   `>=1.0.0 <2.0.0` — every comparator must hold;
/// - a hyphen range `1.2.3 - 2.3.4`, inclusive at both ends, whose
///   endpoints may also be partial versions;
/// - a union of any of the above joined by `||` — the version
///   satisfies the expression when it satisfies at least one
///   branch. Every branch is validated: a malformed branch makes
///   the whole expression an error, even when another branch
///   would have matched.
///
/// Prerelease handling follows npm: desugared exclusive upper
/// bounds use the `-0` form (`^1.2.3` := `>=1.2.3 <2.0.0-0`),
/// so a prerelease of the bound version itself never slips
/// under the bound; and unless `include_prerelease` is set, a
/// version with a prerelease matches a `||` branch only when
/// that branch names a prerelease of the same core version
/// (npm's prerelease gating). With `include_prerelease=true`
/// the gate is off; partial operands' desugared lower bounds
/// then take the `-0` form as well (`>=1.2` := `>=1.2.0-0`),
/// exactly as npm's includePrerelease mode writes them.
///
/// Returns `Err(reason)` when the range itself is malformed.
pub fn Version::satisfies(
  self : Version,
  range : String,
  include_prerelease~ : Bool = false,
) -> Result[Bool, String] {
  // Implemented on top of the compiled `Range`: the expression
  // is parsed (and fully validated) once, then matched.
  match Range::parse(range) {
    Ok(compiled) => Ok(compiled.matches(self, include_prerelease~))
    Err(e) => Err(e)
  }
}
