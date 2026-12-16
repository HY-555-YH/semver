///|
#derive(Eq)
pub(all) enum ChangeKind {
  Identical
  Widened
  Narrowed
  Disjoint
  Changed
}

///|
pub impl Show for ChangeKind with fn to_string(self) {
  match self {
    Identical => "Identical"
    Widened => "Widened"
    Narrowed => "Narrowed"
    Disjoint => "Disjoint"
    Changed => "Changed"
  }
}

///|
/// The three sets partition the union. Each example is the least member
/// of its part, or None exactly when that part is empty.
pub(all) struct RangeDiff {
  kind : ChangeKind
  added : VersionSet
  removed : VersionSet
  overlap : VersionSet
  added_example : @moonsver.Version?
  removed_example : @moonsver.Version?
  overlap_example : @moonsver.Version?
}

///|
pub fn diff_sets(old : VersionSet, new : VersionSet) -> RangeDiff {
  let added = new.difference(old)
  let removed = old.difference(new)
  let overlap = old.intersection(new)
  let kind : ChangeKind = match (added.is_empty(), removed.is_empty()) {
    (true, true) => Identical
    (false, true) => Widened
    (true, false) => Narrowed
    (false, false) => if overlap.is_empty() { Disjoint } else { Changed }
  }
  {
    kind,
    added,
    removed,
    overlap,
    added_example: added.min_version(),
    removed_example: removed.min_version(),
    overlap_example: overlap.min_version(),
  }
}

///|
pub fn diff_ranges(old : @moonsver.Range, new : @moonsver.Range) -> RangeDiff {
  diff_sets(VersionSet::from_range(old), VersionSet::from_range(new))
}

///|
pub fn diff_range_strings(
  old : String,
  new : String,
  old_syntax~ : @moonsver.Syntax = @moonsver.Syntax::npm(),
  new_syntax~ : @moonsver.Syntax = @moonsver.Syntax::npm(),
) -> RangeDiff raise @moonsver.Refused {
  diff_ranges(
    @moonsver.Range::parse(old, syntax=old_syntax),
    @moonsver.Range::parse(new, syntax=new_syntax),
  )
}
