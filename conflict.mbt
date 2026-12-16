///|
pub(all) struct NamedConstraint {
  label : String
  range : @moonsver.Range
  set : VersionSet
}

///|
pub fn NamedConstraint::parse(
  label : String,
  range_str : String,
  syntax~ : @moonsver.Syntax = @moonsver.Syntax::npm(),
) -> NamedConstraint raise @moonsver.Refused {
  let range = @moonsver.Range::parse(range_str, syntax~)
  { label, range, set: VersionSet::from_range(range), }
}

///|
pub(all) enum ConflictAnalysis {
  Satisfiable(combined~ : VersionSet, min_version~ : @moonsver.Version)
  Unsatisfiable(minimal_core~ : Array[NamedConstraint])
}

///|
/// Test deletions in input order. At index i, the remaining constraints
/// are the kept prefix and the untouched suffix after i. A necessary item
/// stays necessary as later deletions can only enlarge an intersection.
pub fn analyze_constraints(
  constraints : Array[NamedConstraint],
) -> ConflictAnalysis {
  let n = constraints.length()
  let suffix = Array::make(n + 1, VersionSet::universal())
  for i = n - 1; i >= 0; i = i - 1 {
    suffix[i] = constraints[i].set.intersection(suffix[i + 1])
  }
  let combined = suffix[0]
  if combined.min_version() is Some(min_version) {
    return Satisfiable(combined~, min_version~)
  }
  let minimal_core = []
  let mut kept = VersionSet::universal()
  for i, constraint in constraints {
    if !kept.is_disjoint(suffix[i + 1]) {
      minimal_core.push(constraint)
      kept = kept.intersection(constraint.set)
    }
  }
  Unsatisfiable(minimal_core~)
}
