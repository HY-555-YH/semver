///|
/// Helper: parse or fail the test with a readable message.
fn must_parse(text : String) -> Version raise {
  match Version::parse(text) {
    Ok(v) => v
    Err(e) => fail("expected '\{text}' to parse, got error: \{e}")
  }
}

///|
fn assert_invalid(text : String) -> Unit raise {
  match Version::parse(text) {
    Ok(v) =>
      fail(
        "expected '\{text}' to be invalid, but it parsed as \{v.to_string()}",
      )
    Err(_) => ()
  }
}

///|
fn assert_satisfies(
  version : String,
  range : String,
  expected : Bool,
) -> Unit raise {
  let v = must_parse(version)
  match v.satisfies(range) {
    Ok(got) => assert_eq(got, expected)
    Err(e) => fail("range '\{range}' unexpectedly errored: \{e}")
  }
}

///|
/// Same, with npm's prerelease gating turned off.
fn assert_satisfies_pre(
  version : String,
  range : String,
  expected : Bool,
) -> Unit raise {
  let v = must_parse(version)
  match v.satisfies(range, include_prerelease=true) {
    Ok(got) => assert_eq(got, expected)
    Err(e) => fail("range '\{range}' unexpectedly errored: \{e}")
  }
}

///|
test "parse simple versions" {
  let v = must_parse("1.2.3")
  assert_eq(v.major, 1)
  assert_eq(v.minor, 2)
  assert_eq(v.patch, 3)
  assert_eq(v.prerelease.length(), 0)
  assert_eq(v.build, "")
  assert_eq(v.is_prerelease(), false)
  let zero = must_parse("0.0.0")
  assert_eq(zero.major, 0)
  let big = must_parse("10.20.30")
  assert_eq(big.major, 10)
  assert_eq(big.minor, 20)
  assert_eq(big.patch, 30)
}

///|
test "parse prerelease and build" {
  let v = must_parse("1.0.0-alpha.1")
  assert_eq(v.prerelease.length(), 2)
  assert_eq(v.prerelease[0], "alpha")
  assert_eq(v.prerelease[1], "1")
  assert_eq(v.is_prerelease(), true)
  let b = must_parse("1.0.0+build.5")
  assert_eq(b.build, "build.5")
  assert_eq(b.prerelease.length(), 0)
  let both = must_parse("2.0.0-rc.1+build.5")
  assert_eq(both.prerelease[0], "rc")
  assert_eq(both.build, "build.5")
  // Hyphens inside identifiers are legal.
  let h = must_parse("1.0.0-x-y-z.-")
  assert_eq(h.prerelease[0], "x-y-z")
  // Build identifiers may contain leading zeros.
  let lb = must_parse("1.0.0+001")
  assert_eq(lb.build, "001")
}

///|
test "parse rejects invalid versions" {
  assert_invalid("")
  assert_invalid("1")
  assert_invalid("1.2")
  assert_invalid("1.2.3.4")
  assert_invalid("v1.2.3")
  assert_invalid("1.2.x")
  assert_invalid("-1.2.3")
  assert_invalid("01.2.3")
  assert_invalid("1.02.3")
  assert_invalid("1.2.03")
  assert_invalid("1.2.3-")
  assert_invalid("1.2.3+")
  assert_invalid("1.2.3-alpha..1")
  assert_invalid("1.2.3-01")
  assert_invalid("1.2.3-alpha_beta")
  assert_invalid("1.2.3+meta..x")
  assert_invalid("1.2.3 ")
  assert_invalid(" 1.2.3")
  assert_invalid("a.b.c")
}

///|
test "to_string round-trips" {
  let samples = [
    "0.0.0", "1.2.3", "10.20.30", "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-0.3.7",
    "1.0.0-x-y-z.-", "1.0.0+build.1", "1.0.0-alpha+001", "2.0.0-rc.1+build.5",
  ]
  for s in samples {
    assert_eq(must_parse(s).to_string(), s)
  }
}

///|
test "precedence chain from the SemVer spec" {
  // The example chain from https://semver.org §11.
  let chain = [
    "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2",
    "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0",
  ]
  for i = 0; i < chain.length() - 1; i = i + 1 {
    let lo = must_parse(chain[i])
    let hi = must_parse(chain[i + 1])
    assert_eq(lo.compare(hi), -1)
    assert_eq(hi.compare(lo), 1)
    assert_eq(lo.compare(lo), 0)
    assert_eq(lo.lt(hi), true)
    assert_eq(hi.gt(lo), true)
    assert_eq(lo.le(lo), true)
    assert_eq(lo.ge(lo), true)
  }
}

///|
test "compare core fields numerically" {
  assert_eq(must_parse("2.0.0").compare(must_parse("1.999.999")), 1)
  assert_eq(must_parse("1.10.0").compare(must_parse("1.9.0")), 1)
  assert_eq(must_parse("1.0.10").compare(must_parse("1.0.9")), 1)
  assert_eq(must_parse("1.0.0").compare(must_parse("1.0.0")), 0)
}

///|
test "build metadata is ignored for precedence and equality" {
  let a = must_parse("1.0.0+aaa")
  let b = must_parse("1.0.0+bbb")
  assert_eq(a.compare(b), 0)
  assert_eq(a.equals(b), true)
  assert_eq(a.identical(b), false)
  assert_eq(a.identical(must_parse("1.0.0+aaa")), true)
  assert_eq(must_parse("1.0.0").equals(must_parse("1.0.0+build")), true)
}

///|
test "range exact and comparison operators" {
  assert_satisfies("1.2.3", "1.2.3", true)
  assert_satisfies("1.2.4", "1.2.3", false)
  assert_satisfies("1.2.3", "=1.2.3", true)
  assert_satisfies("1.2.3", ">1.2.2", true)
  assert_satisfies("1.2.3", ">1.2.3", false)
  assert_satisfies("1.2.3", ">=1.2.3", true)
  assert_satisfies("1.2.3", "<1.2.4", true)
  assert_satisfies("1.2.3", "<=1.2.3", true)
  assert_satisfies("1.2.3", "<=1.2.2", false)
  assert_satisfies("1.2.3", "*", true)
  assert_satisfies("1.2.3", "", true)
  // Prerelease gating (npm default): `<1.0.0` names no
  // prerelease, so a prerelease version is gated out even
  // though it precedes 1.0.0; `include_prerelease=true`
  // restores the plain precedence result.
  assert_satisfies("1.0.0-alpha", "<1.0.0", false)
  assert_satisfies_pre("1.0.0-alpha", "<1.0.0", true)
  assert_satisfies("1.0.0-alpha", ">=1.0.0", false)
}

///|
test "range caret" {
  assert_satisfies("1.2.3", "^1.2.3", true)
  assert_satisfies("1.9.9", "^1.2.3", true)
  assert_satisfies("2.0.0", "^1.2.3", false)
  assert_satisfies("1.2.2", "^1.2.3", false)
  assert_satisfies("0.2.9", "^0.2.3", true)
  assert_satisfies("0.3.0", "^0.2.3", false)
  assert_satisfies("0.0.3", "^0.0.3", true)
  assert_satisfies("0.0.4", "^0.0.3", false)
}

///|
test "range tilde" {
  assert_satisfies("1.2.3", "~1.2.3", true)
  assert_satisfies("1.2.9", "~1.2.3", true)
  assert_satisfies("1.3.0", "~1.2.3", false)
  assert_satisfies("1.2.2", "~1.2.3", false)
  assert_satisfies("2.0.0", "~1.2.3", false)
}

///|
test "range rejects malformed ranges" {
  let v = must_parse("1.2.3")
  match v.satisfies("^banana") {
    Ok(_) => fail("expected malformed range to error")
    Err(_) => ()
  }
  match v.satisfies(">=1.2.3.4") {
    Ok(_) => fail("expected over-long range operand to error")
    Err(_) => ()
  }
}

///|
fn assert_range_invalid(range : String) -> Unit raise {
  let v = must_parse("1.2.3")
  match v.satisfies(range) {
    Ok(got) => fail("expected range '\{range}' to error, got \{got}")
    Err(_) => ()
  }
}

///|
test "range AND comparator sets" {
  // `>=1.0.0 <2.0.0`: every comparator must hold.
  assert_satisfies("1.0.0", ">=1.0.0 <2.0.0", true)
  assert_satisfies("1.5.3", ">=1.0.0 <2.0.0", true)
  assert_satisfies("2.0.0", ">=1.0.0 <2.0.0", false)
  assert_satisfies("0.9.9", ">=1.0.0 <2.0.0", false)
  // Mixed operators, including caret as one member of the set.
  assert_satisfies("1.2.3", ">1.2.2 <=1.2.3", true)
  assert_satisfies("1.2.4", ">1.2.2 <=1.2.3", false)
  assert_satisfies("1.4.0", "^1.2.3 <1.5.0", true)
  assert_satisfies("1.6.0", "^1.2.3 <1.5.0", false)
  // Extra whitespace between comparators is tolerated.
  assert_satisfies("1.5.0", ">=1.0.0   <2.0.0", true)
  // A wildcard member of a set imposes no constraint.
  assert_satisfies("1.5.0", "* >=1.0.0", true)
  assert_satisfies("0.5.0", "* >=1.0.0", false)
  // Malformed members make the whole set malformed.
  assert_range_invalid(">=1.0.0 <banana")
  assert_range_invalid(">=1.0.0 <")
}

///|
test "range hyphen ranges" {
  // `1.2.3 - 2.3.4` is inclusive at both ends.
  assert_satisfies("1.2.3", "1.2.3 - 2.3.4", true)
  assert_satisfies("2.3.4", "1.2.3 - 2.3.4", true)
  assert_satisfies("1.7.0", "1.2.3 - 2.3.4", true)
  assert_satisfies("2.3.5", "1.2.3 - 2.3.4", false)
  assert_satisfies("1.2.2", "1.2.3 - 2.3.4", false)
  assert_satisfies("3.0.0", "1.2.3 - 2.3.4", false)
  // Hyphens inside prerelease identifiers are not separators.
  assert_satisfies("1.0.0-alpha", "1.0.0-alpha - 1.0.0", true)
  assert_satisfies("1.0.0", "1.0.0-alpha - 1.0.0", true)
  assert_satisfies("1.0.1", "1.0.0-alpha - 1.0.0", false)
  // Malformed hyphen ranges error out.
  assert_range_invalid("1.2.3 - banana")
  assert_range_invalid("1.2.3 - 2.3.4 - 3.0.0")
}

///|
test "range partial and wildcard operands" {
  // Bare partials: `1.2` := `>=1.2.0 <1.3.0`, `1` := `>=1.0.0 <2.0.0`.
  assert_satisfies("1.2.0", "1.2", true)
  assert_satisfies("1.2.9", "1.2", true)
  assert_satisfies("1.3.0", "1.2", false)
  assert_satisfies("1.1.9", "1.2", false)
  assert_satisfies("1.0.0", "1", true)
  assert_satisfies("1.9.9", "1", true)
  assert_satisfies("2.0.0", "1", false)
  assert_satisfies("0.9.9", "1", false)
  // Wildcards behave exactly like the matching bare partial.
  assert_satisfies("1.2.5", "1.2.x", true)
  assert_satisfies("1.3.0", "1.2.x", false)
  assert_satisfies("1.2.5", "1.2.*", true)
  assert_satisfies("1.5.0", "1.x", true)
  assert_satisfies("2.0.0", "1.x", false)
  assert_satisfies("1.5.0", "1.*", true)
  assert_satisfies("0.5.0", "0.x", true)
  // Inequality operators shift to the partial's window edge:
  // `>1.2` := `>=1.3.0`, `<=1.2` := `<1.3.0`, `>1` := `>=2.0.0`.
  assert_satisfies("1.2.0", ">=1.2", true)
  assert_satisfies("1.1.9", ">=1.2", false)
  assert_satisfies("1.3.0", ">1.2", true)
  assert_satisfies("1.2.9", ">1.2", false)
  assert_satisfies("1.1.9", "<1.2", true)
  assert_satisfies("1.2.0", "<1.2", false)
  assert_satisfies("1.2.9", "<=1.2", true)
  assert_satisfies("1.3.0", "<=1.2", false)
  assert_satisfies("2.0.0", ">1", true)
  assert_satisfies("1.9.9", ">1", false)
  assert_satisfies("1.9.9", "<=1", true)
  assert_satisfies("2.0.0", "<=1", false)
  // Partials also work inside AND sets.
  assert_satisfies("1.2.5", ">=1.2 <1.3", true)
  assert_satisfies("1.3.0", ">=1.2 <1.3", false)
}

///|
test "range caret and tilde with partial operands" {
  // `^1.2` := `>=1.2.0 <2.0.0`, `^0.2` := `>=0.2.0 <0.3.0`.
  assert_satisfies("1.2.0", "^1.2", true)
  assert_satisfies("1.9.0", "^1.2", true)
  assert_satisfies("2.0.0", "^1.2", false)
  assert_satisfies("1.1.9", "^1.2", false)
  assert_satisfies("0.2.0", "^0.2", true)
  assert_satisfies("0.2.9", "^0.2", true)
  assert_satisfies("0.3.0", "^0.2", false)
  // `^1` := `>=1.0.0 <2.0.0`; `^0` / `^0.0.x` cap at `<1.0.0`.
  assert_satisfies("1.0.0", "^1", true)
  assert_satisfies("2.0.0", "^1", false)
  assert_satisfies("0.9.9", "^0", true)
  assert_satisfies("1.0.0", "^0", false)
  assert_satisfies("0.0.9", "^0.0.x", true)
  assert_satisfies("1.0.0", "^0.0.x", false)
  assert_satisfies("1.2.3", "^1.2.x", true)
  assert_satisfies("2.0.0", "^1.2.x", false)
  // `~1.2` := `>=1.2.0 <1.3.0`, `~1` := `>=1.0.0 <2.0.0`.
  assert_satisfies("1.2.9", "~1.2", true)
  assert_satisfies("1.3.0", "~1.2", false)
  assert_satisfies("1.2.3", "~1.2.x", true)
  assert_satisfies("1.9.9", "~1", true)
  assert_satisfies("2.0.0", "~1", false)
  assert_satisfies("0.9.9", "~0", true)
  assert_satisfies("1.0.0", "~0", false)
}

///|
test "range hyphen ranges with partial endpoints" {
  // A partial high end covers its whole window.
  assert_satisfies("1.2.0", "1.2 - 2", true)
  assert_satisfies("2.9.9", "1.2 - 2", true)
  assert_satisfies("3.0.0", "1.2 - 2", false)
  assert_satisfies("1.1.9", "1.2 - 2", false)
  assert_satisfies("2.3.9", "1.2.3 - 2.3", true)
  assert_satisfies("2.4.0", "1.2.3 - 2.3", false)
  assert_satisfies("1.2.2", "1.2.3 - 2.3", false)
}

///|
test "range rejects malformed partial operands" {
  assert_range_invalid("1.2.3.4")
  assert_range_invalid("1.x.3")
  assert_range_invalid("1..2")
  assert_range_invalid(">=banana")
}

///|
test "range caret 0.0 partial upper bound (regression)" {
  // npm caret table (node-semver README): `^0.0.x` and `^0.0`
  // both desugar to `>=0.0.0 <0.1.0`. A previous version of
  // caret_upper_bound_partial capped them at <1.0.0, so 0.1.0
  // wrongly satisfied `^0.0.x`.
  assert_satisfies("0.0.0", "^0.0.x", true)
  assert_satisfies("0.0.9", "^0.0.x", true)
  assert_satisfies("0.1.0", "^0.0.x", false)
  assert_satisfies("0.0.9", "^0.0", true)
  assert_satisfies("0.1.0", "^0.0", false)
  assert_satisfies("0.9.9", "^0.0", false)
  // With only the major specified, the cap stays at 1.0.0.
  assert_satisfies("0.9.9", "^0", true)
  assert_satisfies("1.0.0", "^0", false)
  assert_satisfies("0.9.9", "^0.x", true)
  assert_satisfies("1.0.0", "^0.x", false)
}

///|
test "range unions" {
  // A version satisfies a union when any branch matches.
  assert_satisfies("1.5.0", "^1.0.0 || ^2.0.0", true)
  assert_satisfies("2.5.0", "^1.0.0 || ^2.0.0", true)
  assert_satisfies("3.0.0", "^1.0.0 || ^2.0.0", false)
  assert_satisfies("0.5.0", "^1.0.0 || ^2.0.0", false)
  assert_satisfies("0.5.0", "<1.0.0 || >=2.0.0", true)
  assert_satisfies("1.5.0", "<1.0.0 || >=2.0.0", false)
  // Branches may be AND sets or hyphen ranges.
  assert_satisfies("1.5.0", ">=1.0.0 <2.0.0 || >=3.0.0", true)
  assert_satisfies("3.5.0", ">=1.0.0 <2.0.0 || >=3.0.0", true)
  assert_satisfies("2.5.0", "1.2.3 - 2.3.4 || ^3.0.0", false)
  assert_satisfies("3.5.0", "1.2.3 - 2.3.4 || ^3.0.0", true)
  // No whitespace around || is fine too.
  assert_satisfies("2.5.0", "^1.0.0||^2.0.0", true)
  // Every branch is validated: a malformed branch errors even
  // when another branch matches (the probe version is 1.2.3).
  assert_range_invalid("1.2.3 || banana")
  assert_range_invalid("banana || 1.2.3")
  assert_range_invalid("^1.0.0 || >=")
}

///|
test "range operator whitespace" {
  // npm tolerates whitespace between operator and version.
  assert_satisfies("1.5.0", ">= 1.0.0 < 2.0.0", true)
  assert_satisfies("2.0.0", ">= 1.0.0 < 2.0.0", false)
  assert_satisfies("1.2.3", ">= 1.2.3", true)
  assert_satisfies("1.2.3", "^ 1.2.3", true)
  assert_satisfies("1.9.0", "^ 1.2.3", true)
  assert_satisfies("1.2.3", "= 1.2.3", true)
  assert_satisfies("1.2.3", "~ 1.2.3", true)
  // Tabs count as whitespace separators too.
  assert_satisfies("1.5.0", ">=1.0.0\t<2.0.0", true)
  assert_satisfies("1.5.0", ">= 1.0.0\t< 2.0.0", true)
  // A dangling operator with no operand is malformed.
  assert_range_invalid(">=")
  assert_range_invalid(">=1.0.0 >")
}

///|
test "parse number overflow boundary" {
  // The cap is 2_147_483_646 (Int32 max minus 1), so that range
  // code can always add 1 to a parsed component safely.
  let v = must_parse("2147483646.0.0")
  assert_eq(v.major, 2147483646)
  assert_eq(must_parse("0.2147483646.0").minor, 2147483646)
  assert_invalid("2147483647.0.0")
  assert_invalid("2147483648.0.0")
  assert_invalid("0.2147483647.0")
  assert_invalid("99999999999999999999.0.0")
  // The same guard applies to range operands.
  assert_range_invalid(">=2147483647")
}

///|
test "traits Show Eq Compare" {
  let a = must_parse("1.0.0+aaa")
  let b = must_parse("1.0.0+bbb")
  // Eq is precedence equality: build metadata is ignored, so
  // == agrees with equals() and with compare() == 0.
  assert_eq(a == b, true)
  assert_eq(a != b, false)
  assert_eq(a == must_parse("1.0.1"), false)
  assert_eq(a.equals(b), true)
  // Compare powers the relational operators.
  assert_eq(must_parse("1.0.0-alpha") < must_parse("1.0.0"), true)
  assert_eq(must_parse("2.0.0") > must_parse("1.9.9"), true)
  assert_eq(a <= b, true)
  assert_eq(a >= b, true)
  assert_eq(must_parse("1.0.0") <= must_parse("1.0.0-alpha"), false)
  // Show renders the canonical form, identical to to_string().
  assert_eq("\{a}", "1.0.0+aaa")
  for s in ["0.0.0", "1.2.3", "1.0.0-alpha.1", "2.0.0-rc.1+build.5"] {
    let v = must_parse(s)
    assert_eq("\{v}", v.to_string())
    assert_eq("\{v}", s)
  }
}

///|
test "traits Array sort orders by precedence" {
  let versions = [
    must_parse("1.0.0"),
    must_parse("1.0.0-rc.1"),
    must_parse("0.9.9"),
    must_parse("1.0.0-alpha"),
    must_parse("2.0.0"),
    must_parse("1.0.0-beta.11"),
    must_parse("1.0.0-beta.2"),
  ]
  versions.sort()
  let expected = [
    "0.9.9", "1.0.0-alpha", "1.0.0-beta.2", "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0",
    "2.0.0",
  ]
  assert_eq(versions.length(), expected.length())
  for i = 0; i < expected.length(); i = i + 1 {
    assert_eq(versions[i].to_string(), expected[i])
  }
}

///|
fn must_compile_range(text : String) -> Range raise {
  match Range::parse(text) {
    Ok(r) => r
    Err(e) => fail("expected range '\{text}' to compile, got error: \{e}")
  }
}

///|
test "Range compile once match many" {
  let r = must_compile_range("^1.2.3 || ~2.0.0")
  assert_eq(r.matches(must_parse("1.2.3")), true)
  assert_eq(r.matches(must_parse("1.9.9")), true)
  assert_eq(r.matches(must_parse("2.0.7")), true)
  assert_eq(r.matches(must_parse("2.1.0")), false)
  assert_eq(r.matches(must_parse("3.0.0")), false)
  assert_eq(r.matches(must_parse("1.2.2")), false)
  let window = must_compile_range(">=1.0.0 <2.0.0")
  assert_eq(window.matches(must_parse("1.9.9")), true)
  assert_eq(window.matches(must_parse("2.0.0")), false)
  let hyphen = must_compile_range("1.2.3 - 2.3.4")
  assert_eq(hyphen.matches(must_parse("2.3.4")), true)
  assert_eq(hyphen.matches(must_parse("2.3.5")), false)
  // Malformed expressions fail at compile time, not match time.
  match Range::parse(">=banana") {
    Ok(_) => fail("expected '>=banana' to fail compilation")
    Err(_) => ()
  }
  match Range::parse("1.2.3 || banana") {
    Ok(_) => fail("expected union with bad branch to fail compilation")
    Err(_) => ()
  }
  // satisfies is implemented on Range and agrees with it.
  let v = must_parse("1.5.0")
  match v.satisfies("^1.2.3 || ~2.0.0") {
    Ok(got) => assert_eq(got, r.matches(v))
    Err(e) => fail("satisfies unexpectedly errored: \{e}")
  }
}

///|
test "Version::new builds a version directly" {
  let v = Version::new(1, 0, 0, prerelease=["alpha"], build="b1")
  assert_eq(v.to_string(), "1.0.0-alpha+b1")
  assert_eq(v.equals(must_parse("1.0.0-alpha+other")), true)
}

///|
test "range prerelease sentinel on exclusive upper bounds (regression)" {
  // npm writes desugared exclusive bounds with a `-0`
  // prerelease (`^1.2.3` := `>=1.2.3 <2.0.0-0`): a prerelease
  // of the bound version precedes the bound itself, so without
  // the sentinel it slips under a plain `<2.0.0`. Found by an
  // independent review (2026-12-07); earlier code used the
  // plain bound everywhere. The bound assertions below run
  // with gating OFF (assert_satisfies_pre): with gating on,
  // they would pass even without the sentinel — a masking
  // flaw caught by the third-round review.
  assert_satisfies_pre("2.0.0-alpha.1", "^1.2.3", false)
  assert_satisfies_pre("1.3.0-alpha.1", "~1.2.3", false)
  assert_satisfies_pre("1.3.0-alpha.1", "1.2.x", false)
  assert_satisfies_pre("2.0.0-alpha.1", "1.x", false)
  assert_satisfies_pre("1.3.0-alpha.1", "<=1.2", false)
  assert_satisfies_pre("1.2.0-alpha.1", "<1.2", false)
  assert_satisfies_pre("2.4.0-alpha.1", "1.2.3 - 2.3", false)
  // In-window prereleases pass the bounds, but by default
  // prerelease gating still stops them (the range names no
  // prerelease); with the gate off they match.
  assert_satisfies("1.5.0-alpha.1", "^1.2.3", false)
  assert_satisfies_pre("1.5.0-alpha.1", "^1.2.3", true)
  assert_satisfies("1.2.9-alpha", "~1.2.3", false)
  assert_satisfies_pre("1.2.9-alpha", "~1.2.3", true)
  // The `>1.2` desugar is `>=1.3.0` with NO sentinel in npm's
  // default mode: a prerelease of 1.3.0 still does not
  // satisfy it, and the release itself does. Under
  // includePrerelease npm writes `>=1.3.0-0` instead, and
  // the prerelease passes.
  assert_satisfies("1.3.0-alpha.1", ">1.2", false)
  assert_satisfies("1.3.0", ">1.2", true)
  assert_satisfies_pre("1.3.0-alpha.1", ">1.2", true)
}

///|
test "range hyphen wildcard low end (regression)" {
  // npm desugars `* - 2.0.0` to `<=2.0.0`: a wildcard low end
  // imposes no lower bound, not even `>=0.0.0`. Earlier code
  // dropped the low end's `specified` count and always applied
  // the `>=0.0.0` check, wrongly rejecting `0.0.0-alpha`.
  // The bounds themselves impose no lower bound; a
  // prerelease version is still subject to gating (the branch
  // names no prerelease), so `0.0.0-alpha` matches only with
  // the gate off — exactly npm's behaviour.
  assert_satisfies("0.0.0-alpha", "* - 2.0.0", false)
  assert_satisfies_pre("0.0.0-alpha", "* - 2.0.0", true)
  assert_satisfies("0.0.0", "* - 2.0.0", true)
  assert_satisfies("2.0.0", "* - 2.0.0", true)
  assert_satisfies("2.0.1", "* - 2.0.0", false)
  assert_satisfies("0.0.0-alpha", "* - *", false)
  assert_satisfies_pre("0.0.0-alpha", "* - *", true)
  assert_satisfies("9.9.9", "* - *", true)
  // Partial ends on either side (added on the re-review's
  // suggestion).
  assert_satisfies("2.3.9", "* - 2.3", true)
  assert_satisfies("2.4.0", "* - 2.3", false)
  assert_satisfies_pre("0.0.0-alpha", "* - 2.3", true)
  assert_satisfies("1.2.0", "1.2 - *", true)
  assert_satisfies("9.9.9", "1.2 - *", true)
  assert_satisfies("1.1.9", "1.2 - *", false)
  // A partial (non-wildcard) low end still bounds from below.
  assert_satisfies("1.1.9", "1.2 - 2", false)
  assert_satisfies("1.2.0", "1.2 - 2", true)
}

///|
test "range hyphen separator whitespace" {
  // Any whitespace run (tabs included) around the hyphen is a
  // separator, as in npm; earlier code only recognised the
  // literal " - " with single spaces.
  assert_satisfies("2.0.0", "1.2.3\t-\t2.3.4", true)
  assert_satisfies("2.3.4", "1.2.3\t-\t2.3.4", true)
  assert_satisfies("2.3.5", "1.2.3\t-\t2.3.4", false)
  assert_satisfies("2.0.0", "1.2.3  -  2.3.4", true)
  assert_range_invalid("1.2.3\t-\tbanana")
  // A hyphen at either end is a malformed hyphen range.
  assert_range_invalid("- 1.0.0 2.0.0")
  assert_range_invalid("1.0.0 2.0.0 -")
}

///|
test "range empty union branch is a wildcard (npm parity)" {
  // node-semver's grammar allows an empty branch in a union
  // and treats it as `*`: `validRange("1.2.3 ||")` returns
  // `"1.2.3||*"`, so `9.9.9` satisfies it. An earlier review
  // flagged this as a bug; the independent re-review showed
  // it is npm parity, pinned here so the behaviour is
  // deliberate rather than accidental.
  assert_satisfies("9.9.9", "1.2.3 ||", true)
  assert_satisfies("9.9.9", "|| 1.2.3", true)
  assert_satisfies("1.2.3", "1.2.3 ||", true)
  assert_satisfies("9.9.9", " >=2.0.0 || ", true)
  // A branch that is present but malformed still errors.
  assert_range_invalid("1.2.3 || banana")
}

///|
test "range prerelease gating" {
  // npm's rule: a prerelease version matches a branch only
  // when some comparator in the branch names a prerelease of
  // the same core version.
  assert_satisfies("1.2.3-alpha", "1.2.3-alpha", true)
  assert_satisfies("1.2.3-beta", ">=1.2.3-alpha", true)
  assert_satisfies("1.2.4-alpha", ">=1.2.3-alpha", false)
  assert_satisfies_pre("1.2.4-alpha", ">=1.2.3-alpha", true)
  assert_satisfies("1.0.0-alpha", "*", false)
  assert_satisfies_pre("1.0.0-alpha", "*", true)
  assert_satisfies("1.5.0-alpha", "^1.2.3", false)
  assert_satisfies_pre("1.5.0-alpha", "^1.2.3", true)
  // Gating is per `||` branch: the second branch names
  // 2.0.0-alpha, so 2.0.0-alpha passes through it.
  assert_satisfies("2.0.0-alpha", "^1.2.3 || ^2.0.0-alpha", true)
  assert_satisfies("2.0.0-alpha", "^1.2.3 || ^2.0.0", false)
  // Hyphen endpoints count as comparators for gating.
  assert_satisfies("1.2.3-beta", "1.2.3-alpha - 1.2.5", true)
  assert_satisfies("1.2.4-alpha", "1.2.3-alpha - 1.2.5", false)
  assert_satisfies_pre("1.2.4-alpha", "1.2.3-alpha - 1.2.5", true)
  // Release versions are never gated.
  assert_satisfies("1.2.4", ">=1.2.3-alpha", true)
  // A prerelease named only by the hyphen high end counts too.
  assert_satisfies("1.2.5-alpha", "1.2.0 - 1.2.5-beta", true)
  // The compiled Range exposes the same option.
  let r = must_compile_range("^1.2.3")
  assert_eq(r.matches(must_parse("1.5.0-alpha")), false)
  assert_eq(r.matches(must_parse("1.5.0-alpha"), include_prerelease=true), true)
}

///|
test "range v-prefixed operands" {
  // npm ranges tolerate a leading `v` on operands;
  // `Version::parse` stays strict (asserted in "parse rejects
  // invalid versions").
  assert_satisfies("1.2.3", "v1.2.3", true)
  assert_satisfies("1.5.0", "^v1.2.3", true)
  assert_satisfies("2.0.0", "^v1.2.3", false)
  assert_satisfies("1.5.0", ">=v1.0.0 <v2.0.0", true)
  assert_satisfies("1.2.5", "v1.2.x", true)
  assert_satisfies("1.7.0", "v1.2.3 - v2.3.4", true)
  assert_satisfies("2.3.5", "v1.2.3 - v2.3.4", false)
  // npm strips only a lowercase `v`; an uppercase `V` is not
  // stripped and makes the operand malformed.
  assert_range_invalid("=V1.2.3")
  assert_range_invalid("V1.2.3")
  assert_range_invalid("v")
  assert_range_invalid(">=v")
}

///|
test "range include_prerelease lower bounds take -0 form" {
  // With includePrerelease, npm writes partial operands'
  // desugared `>=` lower bounds with `-0` too (`>=1.2` :=
  // `>=1.2.0-0`), so a prerelease of the bound is not
  // stranded between `<1.2` and `>=1.2`. Default mode keeps
  // the plain bound (and gating applies anyway).
  assert_satisfies_pre("1.2.0-alpha", ">=1.2", true)
  assert_satisfies_pre("1.2.0-alpha", "1.2", true)
  assert_satisfies_pre("1.2.0-alpha", "1.2.x", true)
  assert_satisfies_pre("1.2.0-alpha", "^1.2", true)
  assert_satisfies_pre("1.2.0-alpha", "~1.2", true)
  assert_satisfies_pre("1.2.0-alpha", "1.2 - 2.3.4", true)
  assert_satisfies_pre("1.3.0-alpha", ">1.2", true)
  // Full-version lower bounds never take the sentinel.
  assert_satisfies_pre("1.2.3-alpha", ">=1.2.3", false)
  assert_satisfies_pre("1.2.3-alpha", "1.2.3 - 2.0.0", false)
  // Default mode: below the plain bound (or gated), as before.
  assert_satisfies("1.2.0-alpha", ">=1.2", false)
  assert_satisfies("1.2.0-alpha", "1.2 - 2.3.4", false)
}
