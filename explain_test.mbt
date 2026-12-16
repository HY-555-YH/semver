///|
fn checked_explanation(
  text : String,
  candidate : String,
  syntax~ : @moonsver.Syntax = @moonsver.Syntax::npm(),
  policy~ : @moonsver.PrereleasePolicy = @moonsver.SameTuple,
) -> @semver.Explanation raise {
  let r = @moonsver.Range::parse(text, syntax~)
  let v = @moonsver.Version::parse(candidate, syntax~)
  let ex = @semver.explain_str(text, candidate, syntax~, policy~)
  assert_eq(ex.matched, r.satisfies_with(v, policy))
  assert_eq(ex.branches.length(), r.sets().length())
  assert_false(ex.summary.is_empty())
  for i, branch in ex.branches {
    assert_eq(branch.branch_index, i)
    assert_eq(branch.policy, policy)
    assert_eq(branch.comparators_text, r.sets()[i].to_string())
    if branch.gated_by_prerelease {
      assert_true(v.is_prerelease() && branch.failed_comparators.is_empty())
      assert_false(policy == Always)
    }
  }
  if ex.matched {
    assert_true(ex.matched_branch is Some(_))
    assert_eq(ex.nearest_above, None)
    assert_eq(ex.nearest_below, None)
  } else {
    assert_eq(ex.matched_branch, None)
    let set = @semver.VersionSet::from_range_with(r, policy)
    if ex.nearest_above is Some(u) {
      assert_true(u.precedence_cmp(v) > 0 && r.satisfies_with(u, policy))
      let gap = @semver.VersionSet::greater_than(v).intersection(
        @semver.VersionSet::less_than(u),
      )
      assert_true(set.is_disjoint(gap))
    }
    if ex.nearest_below is Some(u) {
      assert_true(u.precedence_cmp(v) < 0 && r.satisfies_with(u, policy))
      let gap = @semver.VersionSet::greater_than(u).intersection(
        @semver.VersionSet::less_than(v),
      )
      assert_true(set.is_disjoint(gap))
    }
  }
  ex
}

///|
test "report the first matching branch and no suggestions" {
  let ex = checked_explanation("^2.0.0 || ^1.0.0 || >=1.0.0", "1.3.0+build")
  assert_true(ex.matched)
  assert_eq(ex.matched_branch, Some(1))
  assert_true(ex.branches[1].failed_comparators.is_empty())
  assert_true(ex.branches[2].failed_comparators.is_empty())
}

///|
test "distinguish failed comparators from prerelease gating on each branch" {
  let ex = checked_explanation("^1.0.0", "1.5.0-beta")
  assert_false(ex.matched)
  assert_true(ex.branches[0].gated_by_prerelease)
  assert_true(ex.branches[0].failed_comparators.is_empty())
  assert_eq(ex.nearest_above, Some(version("1.5.0")))
  let mixed = checked_explanation(">=2.0.0 <1.0.0 || ^1.2.3", "1.5.0-beta")
  assert_false(mixed.branches[0].gated_by_prerelease)
  assert_eq(mixed.branches[0].failed_comparators.map(c => c.to_string()), [
    ">=2.0.0", "<1.0.0",
  ])
  assert_true(mixed.branches[1].gated_by_prerelease)
  assert_true(
    checked_explanation("^1.0.0", "1.5.0-beta", policy=Always).matched,
  )
  let never = checked_explanation(">=1.5.0-alpha", "1.5.0-beta", policy=Never)
  assert_true(never.branches[0].gated_by_prerelease)
  assert_eq(never.nearest_above, Some(version("1.5.0")))
}

///|
test "exclusive lower bounds use the next legal precedence class" {
  let ex = checked_explanation(">2.0.0", "2.0.0")
  assert_eq(ex.nearest_above, Some(version("2.0.1")))
  assert_eq(ex.nearest_below, None)
  assert_eq(ex.branches[0].failed_comparators[0].to_string(), ">2.0.0")
  assert_eq(
    checked_explanation(">2.0.0", "2.0.0", policy=Always).nearest_above,
    Some(version("2.0.1-0")),
  )
  assert_eq(
    checked_explanation(">2.0.0-beta", "2.0.0-beta").nearest_above,
    Some(version("2.0.0-beta.0")),
  )
}

///|
test "two attained nearest neighbors across branches" {
  let ex = checked_explanation(">=1.0.0 <=2.0.0 || >=10.0.0", "2.0.1")
  assert_eq(ex.nearest_below, Some(version("2.0.0")))
  assert_eq(ex.nearest_above, Some(version("10.0.0")))
  let ruby = checked_explanation(
    "!=1.2.3",
    "1.2.3+build",
    syntax=@moonsver.Syntax::ruby(),
  )
  assert_eq(ruby.nearest_below, Some(version("1.2.2")))
  assert_eq(ruby.nearest_above, Some(version("1.2.4")))
}

///|
test "an open upper limit need not have a nearest lower version" {
  for
    text in ["<2.0.0", ">=1.0.0 <1.0.0", ">=2.0.0-alpha <2.0.0", "<2.0.0-beta"] {
    let ex = checked_explanation(text, "2.0.0")
    assert_false(ex.matched)
    assert_eq(ex.nearest_below, None)
    assert_eq(ex.nearest_above, None)
  }
  let ex = checked_explanation("<2.0.0-alpha.0", "2.0.0")
  assert_eq(ex.nearest_below, Some(version("2.0.0-alpha")))
}

///|
test "diagnoses agree with upstream across policies and boundary samples" {
  for
    text in [
      "^1.2.3", "1.2.3-alpha || >=1.3.0 <2.0.0-beta", ">1.2.3 <1.2.4-0", "*", "<1.2.3-0 || >=1.5.0",
    ] {
    for p in [@moonsver.SameTuple, Always, Never] {
      for v in samples() {
        let _ = checked_explanation(text, v.to_string(), policy=p)
      }
    }
  }
}
