///|
fn version(text : String) -> @moonsver.Version raise @moonsver.Refused {
  @moonsver.Version::parse(text, syntax=@moonsver.Syntax::strict())
}

///|
fn with_policy(
  text : String,
  policy : @moonsver.PrereleasePolicy,
) -> @semver.VersionSet raise @moonsver.Refused {
  @semver.VersionSet::from_range_with(@moonsver.Range::parse(text), policy)
}

///|
fn samples() -> Array[@moonsver.Version] raise @moonsver.Refused {
  let vs = []
  for
    core in [
      "0.0.0", "0.0.1", "0.2.3", "1.0.0", "1.2.3", "1.2.4", "1.3.0", "1.5.0", "1.9.9",
      "2.0.0", "2.0.1", "18446744073709551616.0.0",
    ] {
    for
      suffix in [
        "-0", "-0.0", "-18446744073709551616", "-alpha", "-alpha.0", "-alpha.1",
        "-beta", "-rc.1", "-z", "", "+build.7",
      ] {
      vs.push(version(core + suffix))
    }
  }
  vs
}

///|
fn check_witness(set : @semver.VersionSet) -> Unit raise {
  match set.min_version() {
    None => assert_true(set.is_empty())
    Some(w) => {
      assert_false(set.is_empty())
      assert_true(set.contains(w))
      assert_true(set.is_disjoint(@semver.VersionSet::less_than(w)))
    }
  }
  if set.max_version() is Some(w) {
    assert_true(set.contains(w))
    assert_true(set.is_disjoint(@semver.VersionSet::greater_than(w)))
  }
}

///|
test "membership agrees with moonsver for 4 grammars x 24 ranges x 3 policies x 132 versions" {
  let common = [
    "*", "1.2.3", "=1.2.3+meta", "=1.2.3-alpha", ">=0.0.0-0 <0.0.0", ">0.0.0 <=0.0.1",
    ">1.2.3 <1.2.4-0", ">=1.2.3-alpha <1.2.3", ">=1.2.3-alpha.0 <1.2.3-beta", ">=1.2.3-0 <1.2.3-alpha",
    ">1.2.3-alpha <=1.2.3-alpha.0", ">=1.0.0, <2.0.0", ">1.0.0-beta <=2.0.0-rc.1",
    ">1.2.3-18446744073709551616 <1.2.3-z", ">=1.2.3 <1.2.3", ">=1.2.3-0 <=1.2.3",
    ">=1.2.3 <=1.2.3", ">1.0.0 <=1.2.4-alpha", ">=18446744073709551616.0.0-0 <18446744073709551616.0.1",
    ">=1.2.3-alpha, >=1.2.3-beta, <2.0.0",
  ]
  let variants = [
    (
      @moonsver.Syntax::npm(),
      [
        "^1.0.0 || ~2.0.1", "0.2.x || 1.2.3-alpha - 1.5.0", ">=1.2.3-beta <1.2.3 || >=1.0.0 <1.2.3-beta",
        ">=1.2.3 || <1.2.3-alpha",
      ],
    ),
    (
      @moonsver.Syntax::cargo(),
      ["1.2.3, <1.5.0", "^0.2.3, >=0.2.3", "~1.2, >=1.2.3", "1.*, <2.0.0"],
    ),
    (
      @moonsver.Syntax::ruby(),
      [
        "~> 1.2, !=1.5.0", ">=1.0.0 !=1.2.3-alpha <2.0.0", "~> 1.2.3, !=1.2.4", "!=1.2.3 !=1.2.4 !=1.2.3-beta",
      ],
    ),
    (
      @moonsver.Syntax::strict(),
      [
        "<0.0.0-0", ">1.2.3-alpha.0 <1.2.3-alpha.1", ">=1.2.3-0, <1.2.4-0", ">=1.0.0, =1.5.0, <=2.0.0",
      ],
    ),
  ]
  let vs = samples()
  assert_eq(vs.length(), 132)
  let mut count = 0
  for variant in variants {
    for text in common + variant.1 {
      let r = @moonsver.Range::parse(text, syntax=variant.0)
      for p in [@moonsver.SameTuple, Always, Never] {
        let set = @semver.VersionSet::from_range_with(r, p)
        check_witness(set)
        for v in vs {
          assert_eq(
            set.contains(v),
            r.satisfies_with(v, p),
            msg="\{variant.0} \{text}, version \{v}",
          )
          count += 1
        }
      }
    }
  }
  assert_eq(count, 38016)
}

///|
fn operands() -> Array[@semver.VersionSet] raise @moonsver.Refused {
  [
    @semver.VersionSet::empty(),
    @semver.VersionSet::universal(),
    @semver.VersionSet::releases_only(),
    with_policy(">=1.2.3-alpha <1.2.3 || ^2.0.1", SameTuple),
    with_policy(">=1.2.3-0 <2.0.0-beta", Always),
    with_policy("<=1.2.3-alpha || >=2.0.0-rc.1", Always),
    with_policy(">=0.0.1 <=1.5.0", Never),
    @semver.VersionSet::parse(
      "!=1.2.3-beta !=1.2.4",
      syntax=@moonsver.Syntax::ruby(),
    ),
  ]
}

///|
test "pointwise Boolean laws and counterexample witnesses" {
  let vs = samples()
  let sets = operands()
  for a in sets {
    for b in sets {
      let union = a.union(b)
      let inter = a.intersection(b)
      let diff = a.difference(b)
      let sym = a.symmetric_difference(b)
      let neg = a.complement()
      for set in [union, inter, diff, sym, neg] {
        check_witness(set)
      }
      for v in vs {
        let x = a.contains(v)
        let y = b.contains(v)
        assert_eq(union.contains(v), x || y)
        assert_eq(inter.contains(v), x && y)
        assert_eq(diff.contains(v), x && !y)
        assert_eq(sym.contains(v), x != y)
        assert_eq(neg.contains(v), !x)
      }
      assert_eq(a.is_subset_of(b), diff.is_empty())
      assert_eq(a.is_superset_of(b), b.is_subset_of(a))
      assert_eq(a.is_disjoint(b), inter.is_empty())
      assert_eq(a.is_equivalent_to(b), sym.is_empty())
      match a.witness_outside(b) {
        Some(w) => {
          assert_false(a.is_subset_of(b))
          assert_true(a.contains(w))
          assert_false(b.contains(w))
          assert_eq(Some(w), diff.min_version())
        }
        None => assert_true(a.is_subset_of(b))
      }
    }
  }
}

///|
test "canonical equality, identity, complements, commutativity, associativity, distributivity and De Morgan" {
  let sets = operands()
  let u = @semver.VersionSet::universal()
  let e = @semver.VersionSet::empty()
  for a in sets {
    assert_true(a.intersection(u) == a)
    assert_true(a.union(e) == a)
    assert_true(a.union(a.complement()) == u)
    assert_true(a.intersection(a.complement()) == e)
    assert_true(a.complement().complement() == a)
    for b in sets {
      assert_true(a.union(b) == b.union(a))
      assert_true(a.intersection(b) == b.intersection(a))
      assert_true(
        a.union(b).complement() == a.complement().intersection(b.complement()),
      )
      assert_true(
        a.intersection(b).complement() == a.complement().union(b.complement()),
      )
      for c in sets {
        assert_true(a.union(b).union(c) == a.union(b.union(c)))
        assert_true(
          a.intersection(b).intersection(c) == a.intersection(b.intersection(c)),
        )
        assert_true(
          a.intersection(b.union(c)) ==
          a.intersection(b).union(a.intersection(c)),
        )
        assert_true(
          a.union(b.intersection(c)) == a.union(b).intersection(a.union(c)),
        )
      }
    }
  }
}

///|
test "SameTuple gates before union and before intersecting independent requirements" {
  let text = ">=1.2.3-alpha <1.2.3"
  let a = @semver.VersionSet::parse(text)
  let common = a.intersection(@semver.VersionSet::parse(">=1.2.3-beta"))
  assert_false(common.is_empty())
  assert_true(common.contains(version("1.2.3-rc.1")))
  assert_eq(common.min_version(), Some(version("1.2.3-beta")))
  assert_true(a.intersection(@semver.VersionSet::parse("^1.0.0")).is_empty())
  let allowed = with_policy(text, Always).intersection(
    with_policy("^1.0.0", Always),
  )
  assert_false(allowed.is_empty())
  assert_eq(allowed.min_version(), Some(version("1.2.3-alpha")))
  let separate = @semver.VersionSet::parse(">=1.2.3-beta || ^1.0.0")
  assert_false(separate.contains(version("1.2.3-alpha.1")))
  assert_true(a.contains(version("1.2.3-alpha.1")))
  assert_false(common.contains(version("1.2.3-alpha.1")))
}

///|
test "discrete successors collapse empty gaps and adjacent intervals" {
  for
    text in [
      ">1.2.3 <1.2.4-0", ">1.0.0-alpha <1.0.0-alpha.0", ">18446744073709551616.0.0 <18446744073709551616.0.1-0",
    ] {
    assert_true(with_policy(text, Always).is_empty())
  }
  assert_true(with_policy(">1.2.3", Always) == with_policy(">=1.2.4-0", Always))
  assert_true(
    with_policy("<=1.2.3 || >=1.2.4-0", Always) == with_policy("*", Always),
  )
  assert_true(
    with_policy("<=1.2.3 || >=1.2.4", Never) == with_policy("*", Never),
  )
  assert_true(
    with_policy("<=1.2.3-alpha || >=1.2.3-alpha.0", Always).is_universal(),
  )
  assert_eq(
    with_policy(">18446744073709551616.0.0", Always).min_version(),
    Some(version("18446744073709551616.0.1-0")),
  )
}

///|
test "Ruby exclusion removes a single precedence class" {
  let a = @semver.VersionSet::parse(">=1.0.0 <2.0.0")
  let b = @semver.VersionSet::parse(
    ">=1.0.0 <2.0.0 !=1.5.0",
    syntax=@moonsver.Syntax::ruby(),
  )
  let excluded = version("1.5.0")
  assert_false(b.contains(excluded))
  assert_false(b.contains(version("1.5.0+other")))
  assert_true(a.difference(b) == @semver.VersionSet::singleton(excluded))
  assert_eq(a.witness_outside(b), Some(excluded))
  assert_true(b.is_subset_of(a))
}

///|
test "attained maxima, limit cores, full fibers and proper fibers" {
  for
    text in [
      "*", "<2.0.0", "<1.2.4-0 || >=3.0.0 <4.0.0-0", "<1.2.4", "<1.2.4-beta", "<1.2.4-alpha.1",
    ] {
    assert_eq(with_policy(text, Always).max_version(), None)
  }
  assert_eq(
    with_policy("<1.2.4-0", Always).max_version(),
    Some(version("1.2.3")),
  )
  assert_eq(with_policy("<1.2.4", Never).max_version(), Some(version("1.2.3")))
  assert_eq(with_policy("<2.0.0", Never).max_version(), None)
  assert_eq(
    with_policy("<1.2.4-beta.0", Always).max_version(),
    Some(version("1.2.4-beta")),
  )
  assert_eq(
    with_policy("<=1.2.4", Always).max_version(),
    Some(version("1.2.4")),
  )
  assert_eq(with_policy(">=1.2.4-beta <1.2.4", Always).min_release(), None)
  assert_eq(
    with_policy(">=1.2.4-beta", Always).min_release(),
    Some(version("1.2.4")),
  )
  assert_eq(
    @semver.VersionSet::universal().min_version(),
    Some(version("0.0.0-0")),
  )
  let one = @semver.VersionSet::singleton(version("1.0.0-alpha+sha"))
  assert_eq(one.max_version(), Some(version("1.0.0-alpha")))
  assert_true(one.contains(version("1.0.0-alpha+build")))
}
