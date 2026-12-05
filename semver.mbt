///|
/// A semantic version as defined by SemVer 2.0.0.
///
/// `prerelease` holds the dot-separated prerelease identifiers
/// (empty for a normal release). `build` holds the build metadata
/// without the leading `+` (empty when absent); build metadata is
/// ignored when determining precedence.
pub(all) struct Version {
  major : Int32
  minor : Int32
  patch : Int32
  prerelease : Array[String]
  build : String
}

///|
/// Create a version directly from its parts.
///
/// The parts are trusted (not validated); use `Version::parse`
/// when the input comes from a string you do not control.
pub fn Version::new(
  major : Int32,
  minor : Int32,
  patch : Int32,
  prerelease~ : Array[String] = [],
  build~ : String = "",
) -> Version {
  { major, minor, patch, prerelease, build, }
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_identifier_char(c : Char) -> Bool {
  is_digit(c) || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '-'
}

///|
/// True when every character is a digit and the string is not empty.
fn is_all_digits(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  for c in s {
    if !is_digit(c) {
      return false
    }
  }
  true
}

///|
/// True for strings like "01" that carry a forbidden leading zero.
/// A single "0" is fine.
fn has_leading_zero(s : String) -> Bool {
  s.length() > 1 && s.to_array()[0] == '0'
}

///|
/// Parse a non-negative integer written in decimal.
/// Returns `Err` with a human-readable reason on failure.
fn parse_number(part : String, what : String) -> Result[Int32, String] {
  if part.is_empty() {
    return Err("empty \{what} in version")
  }
  if !is_all_digits(part) {
    return Err("\{what} must be a non-negative integer, got '\{part}'")
  }
  if has_leading_zero(part) {
    return Err("\{what} must not contain a leading zero, got '\{part}'")
  }
  let mut value : Int32 = 0
  for c in part {
    let digit = c.to_int() - '0'.to_int()
    // Overflow guard: a component may be at most 2_147_483_646
    // (Int32 max minus 1). Range bound computations add 1 to a
    // component (e.g. the caret upper bound is major + 1), so
    // every accepted component must leave headroom for that
    // increment without overflowing Int32.
    if value > 214_748_364 || (value == 214_748_364 && digit > 6) {
      return Err("\{what} is too large, got '\{part}'")
    }
    value = value * 10 + digit
  }
  Ok(value)
}

///|
/// Validate one dot-separated identifier list (prerelease or build).
/// When `numeric_no_leading_zero` is true (prerelease), identifiers
/// made only of digits must not have leading zeros.
fn validate_identifiers(
  text : String,
  what : String,
  numeric_no_leading_zero : Bool,
) -> Result[Array[String], String] {
  let parts = text.split(".").to_array()
  let out : Array[String] = []
  for view in parts {
    let part = view.to_owned()
    if part.is_empty() {
      return Err("empty identifier in \{what} '\{text}'")
    }
    for c in part {
      if !is_identifier_char(c) {
        return Err("invalid character '\{c}' in \{what} identifier '\{part}'")
      }
    }
    if numeric_no_leading_zero && is_all_digits(part) && has_leading_zero(part) {
      return Err(
        "numeric \{what} identifier must not contain a leading zero, got '\{part}'",
      )
    }
    out.push(part)
  }
  Ok(out)
}

///|
/// Parse a SemVer 2.0.0 string such as `1.2.3`, `1.0.0-alpha.1`
/// or `2.0.0-rc.1+build.5`.
///
/// Returns `Err(reason)` for any invalid input; the reason is a
/// short human-readable string suitable for showing to a user.
pub fn Version::parse(input : String) -> Result[Version, String] {
  if input.is_empty() {
    return Err("version string is empty")
  }
  let chars = input.to_array()
  // Locate the first '+' (build metadata) and the first '-'
  // before it (prerelease separator). Later hyphens may legally
  // appear inside prerelease/build identifiers.
  let mut plus_index = -1
  let mut hyphen_index = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '+' && plus_index < 0 {
      plus_index = i
    } else if chars[i] == '-' && hyphen_index < 0 && plus_index < 0 {
      hyphen_index = i
    }
  }
  let core_end = if hyphen_index >= 0 {
    hyphen_index
  } else if plus_index >= 0 {
    plus_index
  } else {
    chars.length()
  }
  let core_text = String::from_array(chars[0:core_end])
  // --- build metadata ---
  let mut build = ""
  if plus_index >= 0 {
    let build_text = String::from_array(chars[plus_index + 1:])
    match validate_identifiers(build_text, "build metadata", false) {
      Err(e) => return Err(e)
      Ok(_) => build = build_text
    }
  }
  // --- prerelease ---
  let mut prerelease : Array[String] = []
  if hyphen_index >= 0 {
    let pre_end = if plus_index >= 0 { plus_index } else { chars.length() }
    let pre_text = String::from_array(chars[hyphen_index + 1:pre_end])
    match validate_identifiers(pre_text, "prerelease", true) {
      Err(e) => return Err(e)
      Ok(ids) => prerelease = ids
    }
  }
  // --- core: major.minor.patch ---
  let core_parts = core_text.split(".").to_array()
  if core_parts.length() != 3 {
    return Err(
      "version core must be exactly major.minor.patch, got '\{core_text}'",
    )
  }
  let names = ["major", "minor", "patch"]
  let numbers : Array[Int32] = []
  for i = 0; i < 3; i = i + 1 {
    match parse_number(core_parts[i].to_owned(), names[i]) {
      Err(e) => return Err(e)
      Ok(n) => numbers.push(n)
    }
  }
  Ok({
    major: numbers[0],
    minor: numbers[1],
    patch: numbers[2],
    prerelease,
    build,
  })
}

///|
/// Render the version back to its canonical string form.
/// `Version::parse(v.to_string())` always round-trips.
pub fn Version::to_string(self : Version) -> String {
  let sb = StringBuilder()
  sb.write_string("\{self.major}.\{self.minor}.\{self.patch}")
  if self.prerelease.length() > 0 {
    sb.write_char('-')
    for i = 0; i < self.prerelease.length(); i = i + 1 {
      if i > 0 {
        sb.write_char('.')
      }
      sb.write_string(self.prerelease[i])
    }
  }
  if !self.build.is_empty() {
    sb.write_char('+')
    sb.write_string(self.build)
  }
  sb.to_string()
}

///|
/// True when this version is a prerelease (e.g. `1.0.0-alpha`).
pub fn Version::is_prerelease(self : Version) -> Bool {
  self.prerelease.length() > 0
}

///|
/// `Show` for `Version`: renders exactly what the inherent
/// `Version::to_string` produces, so string interpolation
/// (`"\{v}"`) and generic printing yield the canonical SemVer
/// form. The inherent method remains the single implementation;
/// this impl delegates to it.
pub impl Show for Version with fn to_string(self) {
  Version::to_string(self)
}
