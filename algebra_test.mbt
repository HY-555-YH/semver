///|
/// Black-box tests for range algebra and explainable
/// matching (public API only, via `@semver.`).

///|
fn alg_range(text : String) -> @semver.Range raise {
  match @semver.Range::parse(text) {
    Ok(r) => r
    Err(e) => fail("expected range '\{text}' to parse, got: \{e}")
  }
}

///|
fn alg_version(text : String) -> @semver.Version raise {
  match @semver.Version::parse(text) {
    Ok(v) => v
    Err(e) => fail("expected '\{text}' to parse, got: \{e}")
  }
}

///|
test "algebra intersection of caret and tilde" {
  let both = alg_range("^1.2.3").intersection(alg_range("~1.4.0"))
  assert_eq(both.is_empty(), false)
  assert_eq(both.matches(alg_version("1.4.5")), true)
  assert_eq(both.matches(alg_version("1.5.0")), false)
  assert_eq(both.matches(alg_version("1.3.9")), false)
  assert_eq(both.to_string(), ">=1.4.0 <1.5.0-0")
}

///|
test "algebra empty intersection" {
  let both = alg_range("^1.0.0").intersection(alg_range("^2.0.0"))
  assert_eq(both.is_empty(), true)
  assert_eq(both.matches(alg_version("1.5.0")), false)
  assert_eq(both.matches(alg_version("2.5.0")), false)
  assert_eq(both.to_string(), "<0.0.0-0")
}

///|
test "algebra intersection distributes over union" {
  let both = alg_range("^1.0.0 || ^2.0.0").intersection(
    alg_range(">=1.5.0 <2.5.0"),
  )
  assert_eq(both.matches(alg_version("1.7.0")), true)
  assert_eq(both.matches(alg_version("2.2.0")), true)
  assert_eq(both.matches(alg_version("1.2.0")), false)
  assert_eq(both.matches(alg_version("2.7.0")), false)
}

///|
test "algebra subset relations" {
  assert_eq(alg_range("~1.2.3").is_subset_of(alg_range("^1.0.0")), true)
  assert_eq(alg_range("^1.0.0").is_subset_of(alg_range("~1.2.3")), false)
  assert_eq(alg_range("1.2.x").is_subset_of(alg_range("1.x")), true)
  assert_eq(alg_range("*").is_subset_of(alg_range("*")), true)
  assert_eq(alg_range("^1.0.0").is_subset_of(alg_range("*")), true)
  assert_eq(alg_range("*").is_subset_of(alg_range("^1.0.0")), false)
}

///|
test "algebra subset across union branches" {
  assert_eq(
    alg_range("^1.0.0").is_subset_of(alg_range("^1.0.0 || ^2.0.0")),
    true,
  )
  assert_eq(
    alg_range("^1.0.0 || ^2.0.0").is_subset_of(alg_range("^1.0.0")),
    false,
  )
  // Covered only by combining two branches of the other side.
  assert_eq(
    alg_range(">=1.0.0 <2.0.0-0 || >=2.0.0 <3.0.0-0").is_subset_of(
      alg_range("^1.0.0 || ^2.0.0"),
    ),
    true,
  )
  // But >=1.0.0 <3.0.0-0 also accepts 2.0.0 prereleases,
  // which neither caret branch does: not a subset.
  assert_eq(
    alg_range(">=1.0.0 <3.0.0-0").is_subset_of(alg_range("^1.0.0 || ^2.0.0")),
    false,
  )
}

///|
test "algebra equivalence of different spellings" {
  assert_eq(
    alg_range("1.2.x").is_equivalent_to(alg_range(">=1.2.0 <1.3.0-0")),
    true,
  )
  assert_eq(
    alg_range("^1.2.3").is_equivalent_to(alg_range(">=1.2.3 <2.0.0-0")),
    true,
  )
  assert_eq(
    alg_range("^1.2.3").is_equivalent_to(alg_range(">=1.2.3 <2.0.0")),
    false,
  )
  assert_eq(
    alg_range("1.2.3 - 2.3.4").is_equivalent_to(alg_range(">=1.2.3 <=2.3.4")),
    true,
  )
}

///|
test "algebra emptiness" {
  assert_eq(alg_range(">=2.0.0 <1.0.0").is_empty(), true)
  assert_eq(alg_range(">1.0.0 <1.0.0").is_empty(), true)
  assert_eq(alg_range(">=1.0.0 <=1.0.0").is_empty(), false)
  assert_eq(alg_range("*").is_empty(), false)
  assert_eq(alg_range("^0.0.3").is_empty(), false)
}

///|
test "algebra point-touching intervals" {
  // <1.0.0 and >1.0.0 leave 1.0.0 itself uncovered.
  assert_eq(
    alg_range(">=0.0.0").is_subset_of(alg_range("<1.0.0 || >1.0.0")),
    false,
  )
  // <=1.0.0 and >1.0.0 together cover everything from 0.
  assert_eq(
    alg_range(">=0.0.0").is_subset_of(alg_range("<=1.0.0 || >1.0.0")),
    true,
  )
}

///|
test "algebra exact point intersection" {
  let both = alg_range(">=1.0.0 <=2.0.0").intersection(
    alg_range(">=2.0.0 <=3.0.0"),
  )
  assert_eq(both.to_string(), "=2.0.0")
  assert_eq(both.matches(alg_version("2.0.0")), true)
  assert_eq(both.matches(alg_version("2.0.1")), false)
}

///|
test "algebra prerelease bounds" {
  let both = alg_range(">=1.2.3-alpha <1.2.3").intersection(
    alg_range(">=1.2.3-beta"),
  )
  assert_eq(both.is_empty(), false)
  assert_eq(
    both.matches(alg_version("1.2.3-rc.1"), include_prerelease=true),
    true,
  )
  assert_eq(
    both.matches(alg_version("1.2.3-alpha.1"), include_prerelease=true),
    false,
  )
}

///|
test "explain matched version" {
  let ex = alg_range("^1.2.3").explain(alg_version("1.5.0"))
  assert_eq(ex.matched, true)
  assert_eq(ex.reasons.length(), 1)
  match ex.nearest {
    Some(v) => assert_eq(v.to_string(), "1.5.0")
    None => fail("expected nearest to be the version itself")
  }
}

///|
test "explain below lower bound" {
  let ex = alg_range("^1.2.3").explain(alg_version("1.0.0"))
  assert_eq(ex.matched, false)
  assert_eq(ex.reasons.length() >= 1, true)
  match ex.nearest {
    Some(v) => assert_eq(v.to_string(), "1.2.3")
    None => fail("expected nearest lower bound 1.2.3")
  }
}

///|
test "explain above upper bound" {
  let ex = alg_range(">=1.0.0 <=2.0.0").explain(alg_version("3.0.0"))
  assert_eq(ex.matched, false)
  match ex.nearest {
    Some(v) => assert_eq(v.to_string(), "2.0.0")
    None => fail("expected nearest upper bound 2.0.0")
  }
}

///|
test "explain names the failing comparator" {
  let ex = alg_range(">=1.0.0 <2.0.0").explain(alg_version("2.5.0"))
  assert_eq(ex.matched, false)
  let mut mentions = false
  for reason in ex.reasons {
    if reason.contains("<2.0.0") {
      mentions = true
    }
  }
  assert_eq(mentions, true)
}

///|
test "explain prerelease gating" {
  let ex = alg_range("^1.2.3").explain(alg_version("1.5.0-beta"))
  assert_eq(ex.matched, false)
  let mut mentions = false
  for reason in ex.reasons {
    if reason.contains("prerelease gating") {
      mentions = true
    }
  }
  assert_eq(mentions, true)
  // With the gate off the same version matches.
  let ex2 = alg_range("^1.2.3").explain(
    alg_version("1.5.0-beta"),
    include_prerelease=true,
  )
  assert_eq(ex2.matched, true)
}

///|
test "explain via Version and malformed range" {
  match alg_version("0.9.0").explain("^1.0.0") {
    Ok(ex) => assert_eq(ex.matched, false)
    Err(e) => fail("unexpected error: \{e}")
  }
  match alg_version("1.0.0").explain(">=banana") {
    Ok(_) => fail("expected malformed range to be rejected")
    Err(_) => ()
  }
}

///|
test "range to_string round trip" {
  let original = alg_range("^1.2.3 || ~2.0.0")
  let rendered = original.to_string()
  let reparsed = alg_range(rendered)
  assert_eq(original.is_equivalent_to(reparsed), true)
}

///|
test "explain gating on hyphen and interval branches" {
  let ex = alg_range("1.2.3-alpha - 2.0.0").explain(alg_version("1.5.0-beta"))
  assert_eq(ex.matched, false)
  let mut mentions = false
  for reason in ex.reasons {
    if reason.contains("prerelease gating") {
      mentions = true
    }
    assert_eq(reason.contains("outside"), false)
  }
  assert_eq(mentions, true)
  let both = alg_range(">=1.2.3-alpha <1.2.3").intersection(
    alg_range(">=1.2.3-beta"),
  )
  let ex2 = both.explain(alg_version("1.2.3-rc.1"))
  assert_eq(ex2.matched, false)
  let mut mentions2 = false
  for reason in ex2.reasons {
    if reason.contains("prerelease gating") {
      mentions2 = true
    }
  }
  assert_eq(mentions2, true)
}

///|
test "explain nearest is an accepted bound" {
  // >2.0.0 does not accept 2.0.0 itself, so it must not be
  // reported as the nearest accepted bound.
  let ex = alg_range(">2.0.0").explain(alg_version("2.0.0"))
  assert_eq(ex.matched, false)
  match ex.nearest {
    Some(v) => fail("expected no nearest bound, got \{v.to_string()}")
    None => ()
  }
  let ex2 = alg_range(">=2.0.0").explain(alg_version("1.0.0"))
  match ex2.nearest {
    Some(v) => assert_eq(v.to_string(), "2.0.0")
    None => fail("expected nearest bound 2.0.0")
  }
}
