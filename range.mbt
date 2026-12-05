///|
/// The comparison operators supported in a range expression.
pub(all) enum RangeOp {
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
/// `^1.2.3` := `>=1.2.3 <2.0.0`, `^0.2.3` := `>=0.2.3 <0.3.0`,
/// `^0.0.3` := `>=0.0.3 <0.0.4`.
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
/// `~1.2.3` := `>=1.2.3 <1.3.0`.
fn tilde_upper_bound(base : Version) -> Version {
  Version::new(base.major, base.minor + 1, 0)
}

///|
/// Check this version against one single comparator token such as
/// `>=1.2.3` or `^0.2.3`. The operand must be a full version.
fn Version::satisfies_single(
  self : Version,
  token : String,
) -> Result[Bool, String] {
  let (op, operand) = split_range(token)
  let base = match Version::parse(operand) {
    Err(e) => return Err("invalid range '\{token}': \{e}")
    Ok(v) => v
  }
  let cmp = self.compare(base)
  match op {
    Exact => Ok(cmp == 0)
    Greater => Ok(cmp > 0)
    GreaterEq => Ok(cmp >= 0)
    Less => Ok(cmp < 0)
    LessEq => Ok(cmp <= 0)
    Caret => Ok(cmp >= 0 && self.compare(caret_upper_bound(base)) < 0)
    Tilde => Ok(cmp >= 0 && self.compare(tilde_upper_bound(base)) < 0)
  }
}

///|
/// Check a hyphen range `low - high` (both ends inclusive, npm
/// semantics for full versions). `parts` is the range text already
/// split on `" - "`; anything other than exactly two full-version
/// endpoints is an error.
fn Version::satisfies_hyphen(
  self : Version,
  parts : Array[String],
  original : String,
) -> Result[Bool, String] {
  if parts.length() != 2 {
    return Err(
      "invalid hyphen range '\{original}': expected exactly two versions",
    )
  }
  let low = match Version::parse(parts[0].trim().to_owned()) {
    Err(e) => return Err("invalid hyphen range '\{original}': \{e}")
    Ok(v) => v
  }
  let high = match Version::parse(parts[1].trim().to_owned()) {
    Err(e) => return Err("invalid hyphen range '\{original}': \{e}")
    Ok(v) => v
  }
  Ok(self.compare(low) >= 0 && self.compare(high) <= 0)
}

///|
/// Check whether this version satisfies a range expression.
///
/// Supported forms (semantics follow npm semver):
///
/// - a single comparator: an exact version, `=`, `>`, `>=`, `<`,
///   `<=`, `^` (caret) or `~` (tilde);
/// - the wildcard `*` / `x` / empty string, which matches anything;
/// - a space-separated AND set of comparators, e.g.
///   `>=1.0.0 <2.0.0` — every comparator must hold;
/// - a hyphen range `1.2.3 - 2.3.4`, inclusive at both ends.
///
/// Simplifications compared with full npm semver (documented in
/// the README): no `||` unions, comparator operands must be full
/// `major.minor.patch` versions, and there is no special
/// prerelease gating — precedence comparison is applied uniformly.
///
/// Returns `Err(reason)` when the range itself is malformed.
pub fn Version::satisfies(
  self : Version,
  range : String,
) -> Result[Bool, String] {
  let trimmed = range.trim().to_owned()
  if trimmed.is_empty() || trimmed == "*" || trimmed == "x" || trimmed == "X" {
    return Ok(true)
  }
  // A hyphen range is the only form whose tokens are not
  // comparators; the separator is " - " (spaces included), so
  // hyphens inside prerelease identifiers never trigger it.
  let hyphen_parts = trimmed.split(" - ").to_array()
  if hyphen_parts.length() > 1 {
    let parts : Array[String] = []
    for p in hyphen_parts {
      parts.push(p.to_owned())
    }
    return self.satisfies_hyphen(parts, trimmed)
  }
  // Otherwise the expression is a space-separated AND set of
  // comparators (a single comparator is a one-element set).
  let tokens = trimmed.split(" ").to_array()
  for view in tokens {
    let token = view.to_owned()
    if token.is_empty() {
      continue
    }
    if token == "*" || token == "x" || token == "X" {
      continue
    }
    match self.satisfies_single(token) {
      Err(e) => return Err(e)
      Ok(false) => return Ok(false)
      Ok(true) => ()
    }
  }
  Ok(true)
}
