///|
fn release_version(core : Core) -> @moonsver.Version {
  @moonsver.Version::from_bigint(core.0, core.1, core.2)
}

///|
type Core = (@bigint.BigInt, @bigint.BigInt, @bigint.BigInt)

///|
type Pre = Array[@moonsver.Identifier]

///|
let cores : Domain[Core] = {
  let zero = @bigint.BigInt::from_int(0)
  { least: (zero, zero, zero), order: (x, y) => x.compare(y), }
}

///|
let pres : Domain[Pre] = {
  least: [@moonsver.Identifier::numeric(0)],
  order: (x, y) => x.lexical_compare(y),
}

///|
fn core_of(v : @moonsver.Version) -> Core {
  (v.major(), v.minor(), v.patch())
}

///|
fn next_core(c : Core) -> Core {
  (c.0, c.1, c.2 + @bigint.BigInt::from_int(1))
}

///|
fn prev_core(c : Core) -> Core? {
  if c.2.compare_int(0) > 0 {
    Some((c.0, c.1, c.2 - @bigint.BigInt::from_int(1)))
  } else {
    None
  }
}

///|
fn next_pre(p : Pre) -> Pre {
  p + pres.least
}

///|
fn prev_pre(p : Pre) -> Pre? {
  if p.length() >= 2 && p.last() == Some(@moonsver.Identifier::numeric(0)) {
    Some(p[:p.length() - 1].to_owned())
  } else {
    None
  }
}

///|
fn pre_text(p : Pre) -> String {
  p.map(id => id.to_string()).join(".")
}

///|
/// Only canonical numeric components and validated identifiers reach this call.
fn pre_version(c : Core, p : Pre) -> @moonsver.Version {
  try! @moonsver.Version::parse(
    "\{release_version(c)}-\{pre_text(p)}",
    syntax=@moonsver.Syntax::strict(),
  )
}

///|
/// A set of precedence classes. Build metadata never affects membership.
/// A core has either one full prerelease fiber, one proper nonempty fiber,
/// or no prereleases. Keeping these cases disjoint makes equality canonical.
pub struct VersionSet {
  priv releases : HalfOpenSet[Core]
  priv pre_bulk_cores : HalfOpenSet[Core]
  priv pre_overrides : Array[(Core, HalfOpenSet[Pre])]
}

///|
pub fn VersionSet::empty() -> VersionSet {
  {
    releases: HalfOpenSet::empty(cores),
    pre_bulk_cores: HalfOpenSet::empty(cores),
    pre_overrides: [],
  }
}

///|
pub fn VersionSet::universal() -> VersionSet {
  {
    releases: HalfOpenSet::universal(cores),
    pre_bulk_cores: HalfOpenSet::universal(cores),
    pre_overrides: [],
  }
}

///|
pub fn VersionSet::releases_only() -> VersionSet {
  {
    releases: HalfOpenSet::universal(cores),
    pre_bulk_cores: HalfOpenSet::empty(cores),
    pre_overrides: [],
  }
}

///|
fn core_point(c : Core) -> HalfOpenSet[Core] {
  HalfOpenSet::from_bounds(cores, c, Some(next_core(c)))
}

///|
pub fn VersionSet::singleton(v : @moonsver.Version) -> VersionSet {
  let c = core_of(v)
  if v.is_prerelease() {
    let p = v.prerelease().to_owned()
    let fiber = HalfOpenSet::from_bounds(pres, p, Some(next_pre(p)))
    { ..VersionSet::empty(), pre_overrides: [(c, fiber)], }
  } else {
    { ..VersionSet::empty(), releases: core_point(c), }
  }
}

///|
/// Every prerelease of a core precedes the release of that core.
fn lower_segment(v : @moonsver.Version, inclusive : Bool) -> VersionSet {
  let c = core_of(v)
  let before = HalfOpenSet::from_bounds(cores, cores.least, Some(c))
  if v.is_stable() {
    let through = HalfOpenSet::from_bounds(
      cores,
      cores.least,
      Some(next_core(c)),
    )
    return {
      releases: if inclusive {
        through
      } else {
        before
      },
      pre_bulk_cores: through,
      pre_overrides: [],
    }
  }
  let p = v.prerelease().to_owned()
  let end = if inclusive { next_pre(p) } else { p }
  let fiber = HalfOpenSet::from_bounds(pres, pres.least, Some(end))
  {
    releases: before,
    pre_bulk_cores: before,
    pre_overrides: if fiber.is_empty() {
      []
    } else {
      [(c, fiber)]
    },
  }
}

///|
pub fn VersionSet::less_than(v : @moonsver.Version) -> VersionSet {
  lower_segment(v, false)
}

///|
pub fn VersionSet::greater_than(v : @moonsver.Version) -> VersionSet {
  lower_segment(v, true).complement()
}

///|
fn atom_always(op : @moonsver.Op, v : @moonsver.Version) -> VersionSet {
  match op {
    Eq => VersionSet::singleton(v)
    Ne => VersionSet::singleton(v).complement()
    Lt => VersionSet::less_than(v)
    Le => lower_segment(v, true)
    Gt => VersionSet::greater_than(v)
    Ge => VersionSet::less_than(v).complement()
  }
}

///|
fn compile_branch(
  branch : @moonsver.ComparatorSet,
  policy : @moonsver.PrereleasePolicy,
) -> VersionSet {
  let mut result = VersionSet::universal()
  let mut anchors = HalfOpenSet::empty(cores)
  for comp in branch.comparators {
    result = result.intersection(atom_always(comp.op, comp.version))
    if policy is SameTuple && comp.version.is_prerelease() {
      anchors = anchors.union(core_point(core_of(comp.version)))
    }
  }
  match policy {
    Always => result
    Never => { ..VersionSet::empty(), releases: result.releases, }
    SameTuple =>
      result.intersection({
        ..VersionSet::releases_only(),
        pre_bulk_cores: anchors,
      })
  }
}

///|
pub fn VersionSet::from_range_with(
  range : @moonsver.Range,
  policy : @moonsver.PrereleasePolicy,
) -> VersionSet {
  let mut result = VersionSet::empty()
  for branch in range.sets() {
    result = result.union(compile_branch(branch, policy))
  }
  result
}

///|
pub fn VersionSet::from_range(range : @moonsver.Range) -> VersionSet {
  VersionSet::from_range_with(range, range.policy())
}

///|
pub fn VersionSet::parse(
  text : String,
  syntax~ : @moonsver.Syntax = @moonsver.Syntax::npm(),
) -> VersionSet raise @moonsver.Refused {
  VersionSet::from_range(@moonsver.Range::parse(text, syntax~))
}

///|
fn VersionSet::fiber(self : VersionSet, core : Core) -> HalfOpenSet[Pre] {
  if self.pre_bulk_cores.contains(core) {
    return HalfOpenSet::universal(pres)
  }
  match self.pre_overrides.binary_search_by(item => item.0.compare(core)) {
    Ok(i) => self.pre_overrides[i].1
    Err(_) => HalfOpenSet::empty(pres)
  }
}

///|
priv enum SetOp {
  Join
  Meet
  Subtract
}

///|
fn[T] apply_op(
  op : SetOp,
  x : HalfOpenSet[T],
  y : HalfOpenSet[T],
) -> HalfOpenSet[T] {
  match op {
    Join => x.union(y)
    Meet => x.intersection(y)
    Subtract => x.difference(y)
  }
}

///|
/// Away from the finite exceptional cores, entire fibers obey the same
/// operation as releases. At each exception, replace the bulk answer once.
fn VersionSet::combine(
  self : VersionSet,
  other : VersionSet,
  op : SetOp,
) -> VersionSet {
  let releases = apply_op(op, self.releases, other.releases)
  let bulk = apply_op(op, self.pre_bulk_cores, other.pre_bulk_cores)
  let keys = self.pre_overrides.map(x => x.0) +
    other.pre_overrides.map(x => x.0)
  if keys.is_empty() {
    return { releases, pre_bulk_cores: bulk, pre_overrides: [], }
  }
  keys.sort()
  let affected = HalfOpenSet::empty(cores)
  let full = HalfOpenSet::empty(cores)
  let pre_overrides = []
  for i, c in keys {
    if i > 0 && keys[i - 1] == c {
      continue
    }
    affected.append_span(c, Some(next_core(c)))
    let ps = apply_op(op, self.fiber(c), other.fiber(c))
    if ps.is_universal() {
      full.append_span(c, Some(next_core(c)))
    } else if !ps.is_empty() {
      pre_overrides.push((c, ps))
    }
  }
  {
    releases,
    pre_bulk_cores: bulk.difference(affected).union(full),
    pre_overrides,
  }
}

///|
pub fn VersionSet::union(self : VersionSet, other : VersionSet) -> VersionSet {
  self.combine(other, Join)
}

///|
pub fn VersionSet::intersection(
  self : VersionSet,
  other : VersionSet,
) -> VersionSet {
  self.combine(other, Meet)
}

///|
pub fn VersionSet::difference(
  self : VersionSet,
  other : VersionSet,
) -> VersionSet {
  self.combine(other, Subtract)
}

///|
pub fn VersionSet::symmetric_difference(
  self : VersionSet,
  other : VersionSet,
) -> VersionSet {
  self.difference(other).union(other.difference(self))
}

///|
pub fn VersionSet::complement(self : VersionSet) -> VersionSet {
  VersionSet::universal().difference(self)
}

///|
pub fn VersionSet::contains(self : VersionSet, v : @moonsver.Version) -> Bool {
  let c = core_of(v)
  if v.is_prerelease() {
    self.fiber(c).contains(v.prerelease().to_owned())
  } else {
    self.releases.contains(c)
  }
}

///|
pub fn VersionSet::is_empty(self : VersionSet) -> Bool {
  self.releases.is_empty() &&
  self.pre_bulk_cores.is_empty() &&
  self.pre_overrides.is_empty()
}

///|
pub fn VersionSet::is_universal(self : VersionSet) -> Bool {
  self.releases.is_universal() && self.pre_bulk_cores.is_universal()
}

///|
pub fn VersionSet::is_subset_of(self : VersionSet, other : VersionSet) -> Bool {
  if !self.releases.is_subset_of(other.releases) ||
    !self.pre_bulk_cores.is_subset_of(other.pre_bulk_cores) {
    return false
  }
  for item in self.pre_overrides {
    if !item.1.is_subset_of(other.fiber(item.0)) {
      return false
    }
  }
  true
}

///|
pub fn VersionSet::is_superset_of(
  self : VersionSet,
  other : VersionSet,
) -> Bool {
  other.is_subset_of(self)
}

///|
pub impl Eq for VersionSet with fn equal(self, other) {
  self.releases == other.releases &&
  self.pre_bulk_cores == other.pre_bulk_cores &&
  self.pre_overrides == other.pre_overrides
}

///|
pub fn VersionSet::is_equivalent_to(
  self : VersionSet,
  other : VersionSet,
) -> Bool {
  self == other
}

///|
pub fn VersionSet::is_disjoint(self : VersionSet, other : VersionSet) -> Bool {
  self.intersection(other).is_empty()
}

///|
/// Extremize the projection onto cores first. This also detects a limit
/// with no predecessor, even if another component has a smaller maximum.
fn VersionSet::occupied(self : VersionSet) -> HalfOpenSet[Core] {
  let partial = HalfOpenSet::empty(cores)
  for item in self.pre_overrides {
    partial.append_span(item.0, Some(next_core(item.0)))
  }
  self.releases.union(self.pre_bulk_cores).union(partial)
}

///|
pub fn VersionSet::min_release(self : VersionSet) -> @moonsver.Version? {
  self.releases.min_element().map(release_version)
}

///|
pub fn VersionSet::min_version(self : VersionSet) -> @moonsver.Version? {
  self
  .occupied()
  .min_element()
  .map(c => {
    match self.fiber(c).min_element() {
      Some(p) => pre_version(c, p)
      None => release_version(c)
    }
  })
}

///|
/// None for empty or unbounded sets, and for unattained upper limits.
pub fn VersionSet::max_version(self : VersionSet) -> @moonsver.Version? {
  self
  .occupied()
  .max_element(prev_core)
  .bind(c => {
    if self.releases.contains(c) {
      Some(release_version(c))
    } else {
      self.fiber(c).max_element(prev_pre).map(p => pre_version(c, p))
    }
  })
}

///|
pub fn VersionSet::witness_outside(
  self : VersionSet,
  other : VersionSet,
) -> @moonsver.Version? {
  self.difference(other).min_version()
}

///|
fn core_text(c : Core) -> String {
  release_version(c).to_string()
}

///|
pub fn VersionSet::to_string(self : VersionSet) -> String {
  if self.is_empty() {
    return "empty"
  }
  if self.is_universal() {
    return "all versions"
  }
  let parts = []
  if !self.releases.is_empty() {
    parts.push("releases \{self.releases.render(core_text)}")
  }
  if !self.pre_bulk_cores.is_empty() {
    parts.push("all prereleases at \{self.pre_bulk_cores.render(core_text)}")
  }
  for item in self.pre_overrides {
    parts.push("\{core_text(item.0)} prereleases \{item.1.render(pre_text)}")
  }
  parts.join(" | ")
}

///|
pub impl Show for VersionSet with fn to_string(self) {
  self.to_string()
}
