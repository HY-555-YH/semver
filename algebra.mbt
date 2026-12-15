///|
/// Range algebra and explainable matching.
///
/// Every range branch desugars to a single interval over the
/// SemVer precedence order (comparators are bounds; caret,
/// tilde, partial and hyphen forms are bound pairs), so a
/// range is a union of intervals. On that model this file
/// provides the operations plain matching cannot answer:
///
/// - `Range::intersection` — the versions both ranges accept;
/// - `Range::is_subset_of` / `Range::is_equivalent_to` —
///   whether one range's accepted set contains / equals
///   another's (e.g. "does tightening this constraint change
///   anything?");
/// - `Range::is_empty` — whether a range accepts nothing at
///   all (e.g. `>=2.0.0 <1.0.0`);
/// - `Range::explain` / `Version::explain` — why a version
///   does or does not match, comparator by comparator, with
///   the nearest accepted bound when one is well-defined.
///
/// Scope note: the algebra works on precedence intervals. It
/// deliberately does not model npm's prerelease gating (a
/// matching-time rule, see `Version::satisfies`): an
/// intersection result is a precedence interval set, and
/// matching a prerelease against it still applies gating
/// unless `include_prerelease=true`. `explain` does report
/// gating when it is the reason a version fails.

///|
/// One precedence interval: lower/upper bounds with
/// inclusivity; `None` is unbounded on that side.
priv struct BoundInterval {
  lo : Version?
  lo_incl : Bool
  hi : Version?
  hi_incl : Bool
}

///|
fn unbounded_interval() -> BoundInterval {
  { lo: None, lo_incl: true, hi: None, hi_incl: true, }
}

///|
fn interval_is_empty(iv : BoundInterval) -> Bool {
  // Below the smallest possible version (`0.0.0-0`): empty.
  match (iv.lo, iv.hi) {
    (None, Some(hi)) =>
      if !iv.hi_incl && hi.compare(Version::new(0, 0, 0, prerelease=["0"])) <= 0 {
        return true
      }
    _ => ()
  }
  match (iv.lo, iv.hi) {
    (Some(lo), Some(hi)) => {
      let cmp = lo.compare(hi)
      cmp > 0 || (cmp == 0 && !(iv.lo_incl && iv.hi_incl))
    }
    _ => false
  }
}

///|
/// The tighter of two lower bounds.
fn tighter_lo(a : (Version?, Bool), b : (Version?, Bool)) -> (Version?, Bool) {
  match (a.0, b.0) {
    (None, _) => b
    (_, None) => a
    (Some(x), Some(y)) => {
      let cmp = x.compare(y)
      if cmp > 0 {
        a
      } else if cmp < 0 {
        b
      } else {
        (a.0, a.1 && b.1)
      }
    }
  }
}

///|
/// The tighter of two upper bounds.
fn tighter_hi(a : (Version?, Bool), b : (Version?, Bool)) -> (Version?, Bool) {
  match (a.0, b.0) {
    (None, _) => b
    (_, None) => a
    (Some(x), Some(y)) => {
      let cmp = x.compare(y)
      if cmp < 0 {
        a
      } else if cmp > 0 {
        b
      } else {
        (a.0, a.1 && b.1)
      }
    }
  }
}

///|
fn interval_intersect(a : BoundInterval, b : BoundInterval) -> BoundInterval {
  let (lo, lo_incl) = tighter_lo((a.lo, a.lo_incl), (b.lo, b.lo_incl))
  let (hi, hi_incl) = tighter_hi((a.hi, a.hi_incl), (b.hi, b.hi_incl))
  { lo, lo_incl, hi, hi_incl, }
}

///|
/// Desugar one comparator to its precedence interval, using
/// the same bound rules as matching (see `comparator_matches`):
/// exclusive upper bounds take the `-0` form, partial operands
/// become windows, `>1.2` shifts to `>=1.3.0`, and so on.
fn comparator_interval(comp : RangeComparator) -> BoundInterval {
  let base = comp.base
  let specified = comp.specified
  if specified == 3 {
    return match comp.op {
      Exact => { lo: Some(base), lo_incl: true, hi: Some(base), hi_incl: true, }
      Greater => { lo: Some(base), lo_incl: false, hi: None, hi_incl: true, }
      GreaterEq => { lo: Some(base), lo_incl: true, hi: None, hi_incl: true, }
      Less => { lo: None, lo_incl: true, hi: Some(base), hi_incl: false, }
      LessEq => { lo: None, lo_incl: true, hi: Some(base), hi_incl: true, }
      Caret =>
        {
          lo: Some(base),
          lo_incl: true,
          hi: Some(exclusive_upper(caret_upper_bound(base))),
          hi_incl: false,
        }
      Tilde =>
        {
          lo: Some(base),
          lo_incl: true,
          hi: Some(exclusive_upper(tilde_upper_bound(base))),
          hi_incl: false,
        }
    }
  }
  let upper = partial_upper_bound(base, specified)
  match comp.op {
    Exact | Tilde =>
      {
        lo: Some(base),
        lo_incl: true,
        hi: Some(exclusive_upper(upper)),
        hi_incl: false,
      }
    Greater => { lo: Some(upper), lo_incl: true, hi: None, hi_incl: true, }
    GreaterEq => { lo: Some(base), lo_incl: true, hi: None, hi_incl: true, }
    Less =>
      {
        lo: None,
        lo_incl: true,
        hi: Some(exclusive_upper(base)),
        hi_incl: false,
      }
    LessEq =>
      {
        lo: None,
        lo_incl: true,
        hi: Some(exclusive_upper(upper)),
        hi_incl: false,
      }
    Caret =>
      {
        lo: Some(base),
        lo_incl: true,
        hi: Some(exclusive_upper(caret_upper_bound_partial(base, specified))),
        hi_incl: false,
      }
  }
}

///|
/// Desugar one branch to its precedence interval.
fn branch_interval(branch : RangeBranch) -> BoundInterval {
  match branch {
    AndSet(comparators) => {
      let mut iv = unbounded_interval()
      for comp in comparators {
        iv = interval_intersect(iv, comparator_interval(comp))
      }
      iv
    }
    Hyphen(low, low_specified, high, high_specified) => {
      let (lo, lo_incl) = if low_specified == 0 {
        (None, true)
      } else {
        (Some(low), true)
      }
      let (hi, hi_incl) = if high_specified == 0 {
        (None, true)
      } else if high_specified == 3 {
        (Some(high), true)
      } else {
        (
          Some(exclusive_upper(partial_upper_bound(high, high_specified))),
          false,
        )
      }
      { lo, lo_incl, hi, hi_incl, }
    }
    Interval(lo, lo_incl, hi, hi_incl) => { lo, lo_incl, hi, hi_incl, }
  }
}

///|
/// Sort key comparison for interval lower bounds: unbounded
/// first, then by version, inclusive before exclusive at the
/// same version.
fn lo_cmp(a : BoundInterval, b : BoundInterval) -> Int32 {
  match (a.lo, b.lo) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(x), Some(y)) => {
      let cmp = x.compare(y)
      if cmp != 0 {
        cmp
      } else if a.lo_incl == b.lo_incl {
        0
      } else if a.lo_incl {
        -1
      } else {
        1
      }
    }
  }
}

///|
/// The range as a normalized union of intervals: empty
/// branches dropped, sorted by lower bound, overlapping or
/// point-touching intervals merged. Two intervals that merely
/// touch at a point both exclude (e.g. `<1.0.0` and `>1.0.0`)
/// stay separate — the touching point is a real gap.
fn range_intervals(range : Range) -> Array[BoundInterval] {
  let raw : Array[BoundInterval] = []
  for branch in range.branches {
    let iv = branch_interval(branch)
    if !interval_is_empty(iv) {
      raw.push(iv)
    }
  }
  normalize_intervals(raw)
}

///|
/// Sort and merge a set of intervals into normalized form.
fn normalize_intervals(raw : Array[BoundInterval]) -> Array[BoundInterval] {
  // Insertion sort by lower bound (branch counts are small).
  for i = 1; i < raw.length(); i = i + 1 {
    let mut j = i
    while j > 0 && lo_cmp(raw[j], raw[j - 1]) < 0 {
      let tmp = raw[j]
      raw[j] = raw[j - 1]
      raw[j - 1] = tmp
      j = j - 1
    }
  }
  let merged : Array[BoundInterval] = []
  for iv in raw {
    if merged.is_empty() {
      merged.push(iv)
      continue
    }
    let last = merged[merged.length() - 1]
    let touches = match (last.hi, iv.lo) {
      (None, _) => true
      (_, None) => true
      (Some(hi), Some(lo)) => {
        let cmp = lo.compare(hi)
        cmp < 0 || (cmp == 0 && (last.hi_incl || iv.lo_incl))
      }
    }
    if touches {
      let (hi, hi_incl) = match (last.hi, iv.hi) {
        (None, _) => (None, true)
        (_, None) => (None, true)
        (Some(x), Some(y)) => {
          let cmp = x.compare(y)
          if cmp > 0 {
            (last.hi, last.hi_incl)
          } else if cmp < 0 {
            (iv.hi, iv.hi_incl)
          } else {
            (last.hi, last.hi_incl || iv.hi_incl)
          }
        }
      }
      merged[merged.length() - 1] = {
        lo: last.lo,
        lo_incl: last.lo_incl,
        hi,
        hi_incl,
      }
    } else {
      merged.push(iv)
    }
  }
  merged
}

///|
/// Build a `Range` from normalized intervals. An empty union
/// becomes one interval that accepts nothing (`<0.0.0-0`,
/// below the smallest possible version).
fn range_of_intervals(intervals : Array[BoundInterval]) -> Range {
  if intervals.is_empty() {
    return {
      branches: [
        Interval(
          None,
          true,
          Some(Version::new(0, 0, 0, prerelease=["0"])),
          false,
        ),
      ],
    }
  }
  let branches : Array[RangeBranch] = []
  for iv in intervals {
    branches.push(Interval(iv.lo, iv.lo_incl, iv.hi, iv.hi_incl))
  }
  { branches, }
}

///|
/// True when this range accepts no version at all, e.g.
/// `>=2.0.0 <1.0.0` or `^1.0.0 || >=3.0.0 <2.0.0` narrowed to
/// nothing. Judged on precedence intervals (see file header
/// for the prerelease-gating scope note).
pub fn Range::is_empty(self : Range) -> Bool {
  range_intervals(self).is_empty()
}

///|
/// The range of versions accepted by both ranges: pairwise
/// interval intersection, normalized. The result is a normal
/// `Range` — match against it, render it with `to_string`,
/// or intersect further. An empty intersection `is_empty`.
pub fn Range::intersection(self : Range, other : Range) -> Range {
  let pieces : Array[BoundInterval] = []
  for a in range_intervals(self) {
    for b in range_intervals(other) {
      let iv = interval_intersect(a, b)
      if !interval_is_empty(iv) {
        pieces.push(iv)
      }
    }
  }
  range_of_intervals(normalize_intervals(pieces))
}

///|
/// Subtract interval `b` from interval `a`, returning the
/// remaining pieces (0, 1 or 2).
fn interval_subtract(
  a : BoundInterval,
  b : BoundInterval,
) -> Array[BoundInterval] {
  // No overlap: a entirely below or above b.
  let below = match (a.hi, b.lo) {
    (Some(hi), Some(lo)) => {
      let cmp = hi.compare(lo)
      cmp < 0 || (cmp == 0 && !(a.hi_incl && b.lo_incl))
    }
    _ => false
  }
  let above = match (b.hi, a.lo) {
    (Some(hi), Some(lo)) => {
      let cmp = hi.compare(lo)
      cmp < 0 || (cmp == 0 && !(b.hi_incl && a.lo_incl))
    }
    _ => false
  }
  if below || above {
    return [a]
  }
  let pieces : Array[BoundInterval] = []
  // Left remainder: the part of a below b's lower bound.
  match b.lo {
    Some(lo) => {
      let left : BoundInterval = {
        lo: a.lo,
        lo_incl: a.lo_incl,
        hi: Some(lo),
        hi_incl: !b.lo_incl,
      }
      if !interval_is_empty(left) {
        pieces.push(left)
      }
    }
    None => ()
  }
  // Right remainder: the part of a above b's upper bound.
  match b.hi {
    Some(hi) => {
      let right : BoundInterval = {
        lo: Some(hi),
        lo_incl: !b.hi_incl,
        hi: a.hi,
        hi_incl: a.hi_incl,
      }
      if !interval_is_empty(right) {
        pieces.push(right)
      }
    }
    None => ()
  }
  pieces
}

///|
/// True when every version this range accepts is also
/// accepted by `other` — e.g. `~1.2.3` is a subset of
/// `^1.0.0`, and `>=1.0.0 <2.0.0` is equivalent to `^1.0.0`
/// up to the `-0` upper-bound form. Judged on precedence
/// intervals (see file header).
pub fn Range::is_subset_of(self : Range, other : Range) -> Bool {
  let others = range_intervals(other)
  for iv in range_intervals(self) {
    let mut pieces = [iv]
    for o in others {
      let next : Array[BoundInterval] = []
      for piece in pieces {
        for rest in interval_subtract(piece, o) {
          next.push(rest)
        }
      }
      pieces = next
      if pieces.is_empty() {
        break
      }
    }
    if !pieces.is_empty() {
      return false
    }
  }
  true
}

///|
/// True when both ranges accept exactly the same set of
/// versions (subset in both directions), however differently
/// they were written: `1.2.x` and `>=1.2.0 <1.3.0-0` are
/// equivalent.
pub fn Range::is_equivalent_to(self : Range, other : Range) -> Bool {
  self.is_subset_of(other) && other.is_subset_of(self)
}

///|
/// Render one interval as comparator text (`>=1.2.3 <2.0.0-0`,
/// `=1.2.3` for a single point, `*` for unbounded).
fn interval_to_string(iv : BoundInterval) -> String {
  match (iv.lo, iv.hi) {
    (None, None) => "*"
    (Some(lo), Some(hi)) =>
      if lo.compare(hi) == 0 && iv.lo_incl && iv.hi_incl {
        "=\{lo.to_string()}"
      } else {
        let lo_op = if iv.lo_incl { ">=" } else { ">" }
        let hi_op = if iv.hi_incl { "<=" } else { "<" }
        "\{lo_op}\{lo.to_string()} \{hi_op}\{hi.to_string()}"
      }
    (Some(lo), None) => {
      let op = if iv.lo_incl { ">=" } else { ">" }
      "\{op}\{lo.to_string()}"
    }
    (None, Some(hi)) => {
      let op = if iv.hi_incl { "<=" } else { "<" }
      "\{op}\{hi.to_string()}"
    }
  }
}

///|
/// Render this range in normalized form: its precedence
/// intervals joined by `||`. The output re-parses to an
/// equivalent range. An empty range renders as `<0.0.0-0`.
pub fn Range::to_string(self : Range) -> String {
  let intervals = range_intervals(self)
  if intervals.is_empty() {
    return "<0.0.0-0"
  }
  let sb = StringBuilder()
  for i = 0; i < intervals.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(" || ")
    }
    sb.write_string(interval_to_string(intervals[i]))
  }
  sb.to_string()
}

///|
/// Why a version does or does not match a range.
///
/// `reasons` is human-readable, one entry per failing
/// comparator (or the prerelease gate) across branches, so a
/// caller can show a user exactly which condition rejected
/// their version instead of a bare `false`. `nearest` is the
/// closest accepted bound when one is well-defined: the
/// smallest lower bound above the version, or failing that
/// the largest inclusive upper bound below it.
pub(all) struct Explanation {
  matched : Bool
  reasons : Array[String]
  nearest : Version?
}

///|
fn comparator_to_string(comp : RangeComparator) -> String {
  let op = match comp.op {
    Exact => "="
    Greater => ">"
    GreaterEq => ">="
    Less => "<"
    LessEq => "<="
    Caret => "^"
    Tilde => "~"
  }
  let operand = if comp.specified == 3 {
    comp.base.to_string()
  } else if comp.specified == 2 {
    "\{comp.base.major}.\{comp.base.minor}.x"
  } else {
    "\{comp.base.major}.x"
  }
  "\{op}\{operand}"
}

///|
/// Explain whether `version` matches this range, and if not,
/// which comparators rejected it and what the nearest
/// accepted bound is. `include_prerelease` has the same
/// meaning as in `Range::matches`; when npm prerelease
/// gating is the reason for rejection, that is stated
/// explicitly instead of blaming a comparator.
pub fn Range::explain(
  self : Range,
  version : Version,
  include_prerelease~ : Bool = false,
) -> Explanation {
  if self.matches(version, include_prerelease~) {
    return {
      matched: true,
      reasons: ["\{version.to_string()} satisfies \{self.to_string()}"],
      nearest: Some(version),
    }
  }
  let reasons : Array[String] = []
  for branch in self.branches {
    match branch {
      AndSet(comparators) => {
        let mut raw_ok = true
        for comp in comparators {
          if !comparator_matches(version, comp, include_prerelease) {
            raw_ok = false
            reasons.push(
              "\{version.to_string()} does not satisfy \{comparator_to_string(comp)}",
            )
          }
        }
        if raw_ok {
          reasons.push(
            "\{version.to_string()} is a prerelease and no comparator names a prerelease of \{version.major}.\{version.minor}.\{version.patch} (npm prerelease gating)",
          )
        }
      }
      Hyphen(_, _, _, _) | Interval(_, _, _, _) => {
        let iv = branch_interval(branch)
        if !branch_matches(version, branch, include_prerelease) {
          if branch_matches(version, branch, true) {
            // Inside the interval, stopped only by gating.
            reasons.push(
              "\{version.to_string()} is a prerelease and no comparator names a prerelease of \{version.major}.\{version.minor}.\{version.patch} (npm prerelease gating)",
            )
          } else {
            reasons.push(
              "\{version.to_string()} is outside \{interval_to_string(iv)}",
            )
          }
        }
      }
    }
  }
  if reasons.is_empty() {
    reasons.push("\{version.to_string()} does not satisfy \{self.to_string()}")
  }
  // Nearest accepted bound: smallest lower bound above the
  // version, else largest inclusive upper bound below it.
  let mut nearest : Version? = None
  for iv in range_intervals(self) {
    match iv.lo {
      Some(lo) =>
        if iv.lo_incl && version.compare(lo) < 0 {
          match nearest {
            None => nearest = Some(lo)
            Some(current) => if lo.compare(current) < 0 { nearest = Some(lo) }
          }
        }
      None => ()
    }
  }
  let nearest_missing = match nearest {
    None => true
    Some(_) => false
  }
  if nearest_missing {
    for iv in range_intervals(self) {
      match iv.hi {
        Some(hi) =>
          if iv.hi_incl && version.compare(hi) > 0 {
            match nearest {
              None => nearest = Some(hi)
              Some(current) => if hi.compare(current) > 0 { nearest = Some(hi) }
            }
          }
        None => ()
      }
    }
  }
  { matched: false, reasons, nearest, }
}

///|
/// Explain whether this version satisfies a range
/// expression: `Version::satisfies` with reasons instead of
/// a bare boolean. Returns `Err(reason)` when the range
/// itself is malformed.
pub fn Version::explain(
  self : Version,
  range : String,
  include_prerelease~ : Bool = false,
) -> Result[Explanation, String] {
  match Range::parse(range) {
    Ok(compiled) => Ok(compiled.explain(self, include_prerelease~))
    Err(e) => Err(e)
  }
}
