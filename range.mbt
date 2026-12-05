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
/// Check whether this version satisfies a single-comparator range
/// expression: an exact version, `=`, `>`, `>=`, `<`, `<=`, `^`
/// (caret) or `~` (tilde), or the wildcard `*` / `x` / empty string.
///
/// Simplifications compared with full npm semver (documented in
/// the README): only one comparator per expression (no
/// space-separated AND sets, no `||` unions, no hyphen ranges),
/// the operand must be a full `major.minor.patch` version, and
/// there is no special prerelease gating — precedence comparison
/// is applied uniformly.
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
  let (op, operand) = split_range(trimmed)
  let base = match Version::parse(operand) {
    Err(e) => return Err("invalid range '\{range}': \{e}")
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
