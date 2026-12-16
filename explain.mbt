///|
pub(all) struct BranchDiagnosis {
  branch_index : Int32
  comparators_text : String
  failed_comparators : Array[@moonsver.Comparator]
  gated_by_prerelease : Bool
  policy : @moonsver.PrereleasePolicy
}

///|
pub(all) struct Explanation {
  matched : Bool
  matched_branch : Int32?
  branches : Array[BranchDiagnosis]
  nearest_above : @moonsver.Version?
  nearest_below : @moonsver.Version?
  summary : String
}

///|
pub extend BranchDiagnosis with Show::{to_string}

///|
pub impl Show for BranchDiagnosis with fn to_string(self) {
  let reason = if !self.failed_comparators.is_empty() {
    "failed " + self.failed_comparators.map(c => c.to_string()).join(", ")
  } else if self.gated_by_prerelease {
    let policy = match self.policy {
      SameTuple => "SameTuple"
      Never => "Never"
      Always => "Always"
    }
    "prerelease blocked by " + policy
  } else {
    "matched"
  }
  "branch \{self.branch_index} [\{self.comparators_text}] \{reason}"
}

///|
pub extend Explanation with Show::{to_string}

///|
pub impl Show for Explanation with fn to_string(self) {
  let lines = [self.summary]
  for branch in self.branches {
    lines.push(branch.to_string())
  }
  if !self.matched {
    let above = self.nearest_above.map(v => v.to_string()).unwrap_or("None")
    let below = self.nearest_below.map(v => v.to_string()).unwrap_or("None")
    lines.push("nearest_above = \{above}")
    lines.push("nearest_below = \{below}")
  }
  lines.join("\n")
}

///|
/// Indices are zero-based. A gate is reported only when every comparator
/// passes in isolation. Suggestions must be attained extrema of the set.
pub fn explain(
  range : @moonsver.Range,
  version : @moonsver.Version,
  policy? : @moonsver.PrereleasePolicy,
) -> Explanation {
  let effective = policy.unwrap_or(range.policy())
  let mut set = VersionSet::empty()
  let mut matched_branch : Int32? = None
  let branches = []
  for i, branch in range.sets() {
    let accepted = compile_branch(branch, effective)
    set = set.union(accepted)
    let hit = accepted.contains(version)
    if hit && matched_branch is None {
      matched_branch = Some(i)
    }
    let failed_comparators = if hit {
      []
    } else {
      branch.comparators.filter(c => {
        !atom_always(c.op, c.version).contains(version)
      })
    }
    branches.push(BranchDiagnosis::{
      branch_index: i,
      comparators_text: branch.to_string(),
      failed_comparators,
      gated_by_prerelease: !hit && failed_comparators.is_empty(),
      policy: effective,
    })
  }
  match matched_branch {
    Some(index) =>
      {
        matched: true,
        matched_branch,
        branches,
        nearest_above: None,
        nearest_below: None,
        summary: "\{version} matches branch \{index}",
      }
    None =>
      {
        matched: false,
        matched_branch,
        branches,
        nearest_above: set
        .intersection(VersionSet::greater_than(version))
        .min_version(),
        nearest_below: set
        .intersection(VersionSet::less_than(version))
        .max_version(),
        summary: "\{version} matches no branch",
      }
  }
}

///|
pub fn explain_str(
  range_str : String,
  version_str : String,
  syntax~ : @moonsver.Syntax = @moonsver.Syntax::npm(),
  policy? : @moonsver.PrereleasePolicy,
) -> Explanation raise @moonsver.Refused {
  let range = @moonsver.Range::parse(range_str, syntax~)
  let version = @moonsver.Version::parse(version_str, syntax~)
  explain(range, version, policy?)
}
