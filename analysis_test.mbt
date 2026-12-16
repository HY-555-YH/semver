///|
test "all five change kinds with disjoint partitions and least witnesses" {
  for
    item in [
      ("^1.0.0", ">=1.0.0 <2.0.0", @semver.Identical),
      ("1.2.3", "^1.0.0", Widened),
      ("^1.0.0", "1.2.3", Narrowed),
      ("^1.0.0", "^2.0.0", Disjoint),
      (">=1.0.0 <3.0.0", ">=2.0.0 <4.0.0", Changed),
      (">2.0.0 <1.0.0", "*", Widened),
      ("<0.0.0", ">1.0.0 <1.0.0", Identical),
    ] {
    let old = @semver.VersionSet::parse(item.0)
    let new = @semver.VersionSet::parse(item.1)
    let d = @semver.diff_sets(old, new)
    assert_true(d.kind == item.2)
    assert_true(d.added.union(d.overlap) == new)
    assert_true(d.removed.union(d.overlap) == old)
    assert_true(d.added.is_disjoint(d.overlap))
    assert_true(d.removed.is_disjoint(d.overlap))
    assert_true(d.added.is_disjoint(d.removed))
    assert_eq(d.added_example, new.witness_outside(old))
    assert_eq(d.removed_example, old.witness_outside(new))
    assert_eq(d.overlap_example, old.intersection(new).min_version())
  }
}

///|
test "Cargo bare version equals npm caret" {
  let d = @semver.diff_range_strings(
    "1.2.3",
    "^1.2.3",
    old_syntax=@moonsver.Syntax::cargo(),
    new_syntax=@moonsver.Syntax::npm(),
  )
  assert_true(d.kind == Identical)
  assert_eq(d.overlap_example, Some(version("1.2.3")))
  assert_eq(d.removed_example, None)
  assert_eq(d.added_example, None)
}

///|
test "Ruby pessimistic to npm tilde loses 1.3.0 first" {
  let d = @semver.diff_range_strings(
    "~> 1.2",
    "~1.2",
    old_syntax=@moonsver.Syntax::ruby(),
  )
  assert_true(d.kind == Narrowed)
  assert_eq(d.removed_example, Some(version("1.3.0")))
  assert_eq(d.overlap_example, Some(version("1.2.0")))
  assert_eq(d.added_example, None)
}

///|
test "empty constraints admit the least prerelease" {
  match @semver.analyze_constraints([]) {
    Satisfiable(combined~, min_version~) => {
      assert_true(combined.is_universal())
      assert_eq(min_version, version("0.0.0-0"))
    }
    Unsatisfiable(minimal_core=_) =>
      fail("the empty intersection must be universal")
  }
}

///|
test "combined satisfiable constraints expose the least witness" {
  let a = @semver.NamedConstraint::parse(
    "a",
    "1.2.3",
    syntax=@moonsver.Syntax::cargo(),
  )
  let b = @semver.NamedConstraint::parse("b", ">=1.5.0")
  match @semver.analyze_constraints([a, b]) {
    Satisfiable(combined~, min_version~) => {
      assert_eq(min_version, version("1.5.0"))
      assert_true(combined == a.set.intersection(b.set))
      assert_true(
        a.range.satisfies(min_version) && b.range.satisfies(min_version),
      )
    }
    Unsatisfiable(minimal_core=_) => fail("expected a common version")
  }
}

///|
fn check_core(
  inputs : Array[@semver.NamedConstraint],
  labels : Array[String],
) -> Unit raise {
  match @semver.analyze_constraints(inputs) {
    Satisfiable(combined=_, min_version=_) =>
      fail("expected inconsistent constraints")
    Unsatisfiable(minimal_core~) => {
      assert_eq(minimal_core.map(c => c.label), labels)
      let mut intersection = @semver.VersionSet::universal()
      for c in minimal_core {
        intersection = intersection.intersection(c.set)
      }
      assert_true(intersection.is_empty())
      for i in 0..<minimal_core.length() {
        let rest = minimal_core.copy()
        let _ = rest.remove(i)
        match @semver.analyze_constraints(rest) {
          Unsatisfiable(minimal_core=_) =>
            fail("deletion did not restore satisfiability")
          Satisfiable(combined~, min_version~) => {
            assert_true(combined.contains(min_version))
            for c in rest {
              assert_true(c.range.satisfies(min_version))
            }
          }
        }
      }
    }
  }
}

///|
test "ordered deletion gives exactly b and c" {
  let inputs = [
    @semver.NamedConstraint::parse("a", "^1.0.0"),
    @semver.NamedConstraint::parse("b", ">=1.5.0"),
    @semver.NamedConstraint::parse("c", "<1.4.0"),
    @semver.NamedConstraint::parse("d", ">=1.0.0"),
  ]
  check_core(inputs, ["b", "c"])
  assert_eq(inputs.map(c => c.label), ["a", "b", "c", "d"])
}

///|
test "SameTuple gating rejects an otherwise overlapping pair" {
  check_core(
    [
      @semver.NamedConstraint::parse("pre", ">=1.2.3-alpha <1.2.3"),
      @semver.NamedConstraint::parse("stable", "^1.0.0"),
    ],
    ["pre", "stable"],
  )
}

///|
test "a three-way conflict with pairwise intersections and duplicate input" {
  check_core(
    [
      @semver.NamedConstraint::parse("early", "1.0.0 || 2.0.0"),
      @semver.NamedConstraint::parse("a", "1.0.0 || 2.0.0"),
      @semver.NamedConstraint::parse("b", "2.0.0 || 3.0.0"),
      @semver.NamedConstraint::parse("c", "1.0.0 || 3.0.0"),
    ],
    ["a", "b", "c"],
  )
  check_core([@semver.NamedConstraint::parse("empty", ">1.0.0 <1.0.0")], [
    "empty",
  ])
}
