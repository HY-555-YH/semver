///|
/// Black-box tests: this file lives in the package's external
/// test package, so it can only use the public API of
/// `hy-555-yh/semver`, exactly as an outside consumer would.
/// Every call goes through the `@semver.` qualifier on purpose.

///|
fn bb_parse(text : String) -> @semver.Version raise {
  match @semver.Version::parse(text) {
    Ok(v) => v
    Err(e) => fail("expected '\{text}' to parse, got error: \{e}")
  }
}

///|
test "bb parse and render via public API" {
  let v = bb_parse("2.0.0-rc.1+build.5")
  assert_eq(v.major, 2)
  assert_eq(v.minor, 0)
  assert_eq(v.patch, 0)
  assert_eq(v.is_prerelease(), true)
  assert_eq(v.to_string(), "2.0.0-rc.1+build.5")
  // Invalid input is an Err, not a panic.
  match @semver.Version::parse("01.2.3") {
    Ok(_) => fail("expected '01.2.3' to be rejected")
    Err(_) => ()
  }
  match @semver.Version::parse("2147483647.0.0") {
    Ok(_) => fail("expected overflowing component to be rejected")
    Err(_) => ()
  }
}

///|
test "bb traits operators sort and interpolation" {
  let a = bb_parse("1.0.0+aaa")
  let b = bb_parse("1.0.0+bbb")
  // Eq via operators: precedence equality, build ignored.
  assert_eq(a == b, true)
  assert_eq(a != bb_parse("1.0.1"), true)
  // Compare via operators.
  assert_eq(bb_parse("1.0.0-alpha") < bb_parse("1.0.0"), true)
  assert_eq(bb_parse("2.0.0") > bb_parse("1.9.9"), true)
  // Show via interpolation.
  assert_eq("\{a}", "1.0.0+aaa")
  // Sorting a plain array needs nothing but the Compare impl.
  let versions = [
    bb_parse("1.0.0"),
    bb_parse("1.0.0-rc.1"),
    bb_parse("0.9.9"),
    bb_parse("1.0.0-alpha"),
    bb_parse("2.0.0"),
  ]
  versions.sort()
  let expected = ["0.9.9", "1.0.0-alpha", "1.0.0-rc.1", "1.0.0", "2.0.0"]
  assert_eq(versions.length(), expected.length())
  for i = 0; i < expected.length(); i = i + 1 {
    assert_eq(versions[i].to_string(), expected[i])
  }
}

///|
test "bb satisfies including unions" {
  let v = bb_parse("1.5.0")
  let cases : Array[(String, Bool)] = [
    ("^1.2.3", true),
    (">=1.0.0 <2.0.0", true),
    ("1.2.3 - 1.9.9", true),
    ("1.2.x", false),
    ("^1.0.0 || ^2.0.0", true),
    ("^2.0.0 || ^3.0.0", false),
    (">= 1.0.0", true),
    ("*", true),
  ]
  for (range, expected) in cases {
    match v.satisfies(range) {
      Ok(got) => assert_eq(got, expected)
      Err(e) => fail("range '\{range}' unexpectedly errored: \{e}")
    }
  }
  // A malformed union branch fails the whole expression.
  match v.satisfies("^1.0.0 || banana") {
    Ok(_) => fail("expected malformed union to error")
    Err(_) => ()
  }
}

///|
test "bb compiled Range via public API" {
  let range = match @semver.Range::parse("^1.2.3 || ~2.0.0") {
    Ok(r) => r
    Err(e) => fail("expected range to compile, got error: \{e}")
  }
  assert_eq(range.matches(bb_parse("1.9.9")), true)
  assert_eq(range.matches(bb_parse("2.0.7")), true)
  assert_eq(range.matches(bb_parse("2.1.0")), false)
  match @semver.Range::parse(">=banana") {
    Ok(_) => fail("expected '>=banana' to fail compilation")
    Err(_) => ()
  }
}
