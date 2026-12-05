///|
/// Lexicographic comparison over raw characters (ASCII order).
///
/// Note: MoonBit's built-in `String::compare` does not give the
/// plain ASCII lexicographic order SemVer requires for
/// alphanumeric identifiers, so we compare character by character.
fn compare_ascii(a : String, b : String) -> Int32 {
  let ac = a.to_array()
  let bc = b.to_array()
  let n = if ac.length() < bc.length() { ac.length() } else { bc.length() }
  for i = 0; i < n; i = i + 1 {
    if ac[i] != bc[i] {
      return if ac[i].to_int() < bc[i].to_int() { -1 } else { 1 }
    }
  }
  if ac.length() == bc.length() {
    0
  } else if ac.length() < bc.length() {
    -1
  } else {
    1
  }
}

///|
/// Compare two prerelease identifiers following SemVer 2.0.0 §11.4:
/// numeric identifiers compare numerically and are always lower
/// than alphanumeric ones; alphanumeric compare in ASCII order.
fn compare_identifier(a : String, b : String) -> Int32 {
  let a_num = is_all_digits(a)
  let b_num = is_all_digits(b)
  if a_num && b_num {
    // No leading zeros are allowed, so a longer digit string is
    // the larger number; equal lengths compare lexicographically.
    if a.length() != b.length() {
      return if a.length() < b.length() { -1 } else { 1 }
    }
    return compare_ascii(a, b)
  }
  if a_num {
    return -1
  }
  if b_num {
    return 1
  }
  compare_ascii(a, b)
}

///|
/// Compare the prerelease parts of two versions.
/// A version without a prerelease has higher precedence than one
/// with a prerelease (SemVer 2.0.0 §11.3).
fn compare_prerelease(a : Array[String], b : Array[String]) -> Int32 {
  if a.length() == 0 && b.length() == 0 {
    return 0
  }
  if a.length() == 0 {
    return 1
  }
  if b.length() == 0 {
    return -1
  }
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < n; i = i + 1 {
    let c = compare_identifier(a[i], b[i])
    if c != 0 {
      return c
    }
  }
  // All shared identifiers are equal: the larger set wins (§11.4.4).
  if a.length() == b.length() {
    0
  } else if a.length() < b.length() {
    -1
  } else {
    1
  }
}

///|
/// Compare two versions by SemVer 2.0.0 precedence.
///
/// Returns a negative number when `self` has lower precedence,
/// zero when both have the same precedence, and a positive number
/// when `self` has higher precedence. Build metadata is ignored,
/// exactly as the specification requires.
pub fn Version::compare(self : Version, other : Version) -> Int32 {
  if self.major != other.major {
    return if self.major < other.major { -1 } else { 1 }
  }
  if self.minor != other.minor {
    return if self.minor < other.minor { -1 } else { 1 }
  }
  if self.patch != other.patch {
    return if self.patch < other.patch { -1 } else { 1 }
  }
  compare_prerelease(self.prerelease, other.prerelease)
}

///|
/// Precedence equality: true when `compare` returns 0.
/// Build metadata is ignored, so `1.0.0+a` equals `1.0.0+b`.
pub fn Version::equals(self : Version, other : Version) -> Bool {
  self.compare(other) == 0
}

///|
/// Full identity: precedence equality plus identical build metadata.
pub fn Version::identical(self : Version, other : Version) -> Bool {
  self.equals(other) && self.build == other.build
}

///|
pub fn Version::lt(self : Version, other : Version) -> Bool {
  self.compare(other) < 0
}

///|
pub fn Version::le(self : Version, other : Version) -> Bool {
  self.compare(other) <= 0
}

///|
pub fn Version::gt(self : Version, other : Version) -> Bool {
  self.compare(other) > 0
}

///|
pub fn Version::ge(self : Version, other : Version) -> Bool {
  self.compare(other) >= 0
}

///|
/// `Eq` for `Version` is precedence equality: build metadata is
/// ignored, exactly like `Version::equals`, so the `==` / `!=`
/// operators agree with `compare` returning 0. Use
/// `Version::identical` when build metadata must also match.
pub impl Eq for Version with fn equal(x, y) {
  Version::compare(x, y) == 0
}

///|
/// `Compare` for `Version` is SemVer 2.0.0 §11 precedence,
/// delegating to the inherent `Version::compare`. This powers
/// the `<` / `<=` / `>` / `>=` operators and generic algorithms
/// such as `Array::sort`.
pub impl Compare for Version with fn compare(x, y) {
  Version::compare(x, y)
}
