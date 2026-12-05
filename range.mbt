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
  // Anything carrying prerelease or build metadata must be a
  // full, strictly valid version.
  let mut has_meta = false
  for c in text {
    if c == '-' || c == '+' {
      has_meta = true
    }
  }
  if has_meta {
    return match Version::parse(text) {
      Ok(v) => Ok((v, 3))
      Err(e) => Err(e)
    }
  }
  let views = text.split(".").to_array()
  if views.length() > 3 {
    return Err("too many components in version '\{text}'")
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
        return Err("numeric component after wildcard in version '\{text}'")
      }
      if part.is_empty() {
        return Err("empty component in version '\{text}'")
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
/// Check this version against one single comparator token such as
/// `>=1.2.3`, `^0.2.3` or `1.2.x`. The operand may be a full or a
/// partial version (see `parse_partial_operand`).
fn Version::satisfies_single(
  self : Version,
  token : String,
) -> Result[Bool, String] {
  let (op, operand) = split_range(token)
  let (base, specified) = match parse_partial_operand(operand) {
    Err(e) => return Err("invalid range '\{token}': \{e}")
    Ok(pair) => pair
  }
  if specified == 0 {
    // The operand was nothing but wildcards, e.g. `>=*`.
    return match op {
      Exact | GreaterEq | LessEq | Caret | Tilde => Ok(true)
      Greater | Less =>
        Err("invalid range '\{token}': operator needs a version")
    }
  }
  let cmp = self.compare(base)
  if specified == 3 {
    return match op {
      Exact => Ok(cmp == 0)
      Greater => Ok(cmp > 0)
      GreaterEq => Ok(cmp >= 0)
      Less => Ok(cmp < 0)
      LessEq => Ok(cmp <= 0)
      Caret => Ok(cmp >= 0 && self.compare(caret_upper_bound(base)) < 0)
      Tilde => Ok(cmp >= 0 && self.compare(tilde_upper_bound(base)) < 0)
    }
  }
  // Partial operand: npm desugars it into a [base, upper) window
  // for exact/tilde, and shifts the comparison point for the
  // inequality operators (`>1.2` := `>=1.3.0`, `<=1.2` := `<1.3.0`).
  let upper = partial_upper_bound(base, specified)
  match op {
    Exact => Ok(cmp >= 0 && self.compare(upper) < 0)
    Greater => Ok(self.compare(upper) >= 0)
    GreaterEq => Ok(cmp >= 0)
    Less => Ok(cmp < 0)
    LessEq => Ok(self.compare(upper) < 0)
    Caret =>
      Ok(
        cmp >= 0 && self.compare(caret_upper_bound_partial(base, specified)) < 0,
      )
    Tilde => Ok(cmp >= 0 && self.compare(upper) < 0)
  }
}

///|
/// Check a hyphen range `low - high` (npm semantics). Endpoints
/// may be partial versions: a partial high end covers its whole
/// window, so `1.2.3 - 2.3` runs up to (but excluding) `2.4.0`,
/// and `1.2 - 2` up to (but excluding) `3.0.0`. `parts` is the
/// range text already split on `" - "`; anything other than
/// exactly two endpoints is an error.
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
  let (low, _) = match parse_partial_operand(parts[0].trim().to_owned()) {
    Err(e) => return Err("invalid hyphen range '\{original}': \{e}")
    Ok(pair) => pair
  }
  let (high, high_specified) = match
    parse_partial_operand(parts[1].trim().to_owned()) {
    Err(e) => return Err("invalid hyphen range '\{original}': \{e}")
    Ok(pair) => pair
  }
  if self.compare(low) < 0 {
    return Ok(false)
  }
  if high_specified == 0 {
    return Ok(true)
  }
  if high_specified == 3 {
    return Ok(self.compare(high) <= 0)
  }
  Ok(self.compare(partial_upper_bound(high, high_specified)) < 0)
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
/// Check one `||`-free branch of a range expression: a hyphen
/// range or a whitespace-separated AND set of comparators.
fn Version::satisfies_branch(
  self : Version,
  branch : String,
) -> Result[Bool, String] {
  let trimmed = branch.trim().to_owned()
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
  // Otherwise the branch is a whitespace-separated AND set of
  // comparators (a single comparator is a one-element set).
  let tokens = split_whitespace(trimmed)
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
    match self.satisfies_single(effective) {
      Err(e) => return Err(e)
      Ok(false) => return Ok(false)
      Ok(true) => ()
    }
  }
  Ok(true)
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
/// Simplification compared with full npm semver (documented in
/// the README): no special prerelease gating — precedence
/// comparison is applied uniformly.
///
/// Returns `Err(reason)` when the range itself is malformed.
pub fn Version::satisfies(
  self : Version,
  range : String,
) -> Result[Bool, String] {
  let branches = range.split("||").to_array()
  let mut matched = false
  for view in branches {
    match self.satisfies_branch(view.to_owned()) {
      Err(e) => return Err(e)
      Ok(hit) => if hit { matched = true }
    }
  }
  Ok(matched)
}
