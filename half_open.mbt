///|
/// Each domain supplies its own order. In particular, identifier arrays need
/// lexicographic order, whereas Array's default Compare checks length first.
priv struct Domain[T] {
  least : T
  order : (T, T) -> Int32
}

///|
#derive(Eq)
priv struct Interval[T] {
  lo : T
  hi : T?
}

///|
/// Sorted, nonempty [lo, hi) intervals. None denotes positive infinity.
/// All writers coalesce touching intervals, so equality is structural.
priv struct HalfOpenSet[T] {
  domain : Domain[T]
  spans : Array[Interval[T]]
}

///|
impl[T : Eq] Eq for HalfOpenSet[T] with fn equal(self, other) {
  self.spans == other.spans
}

///|
fn[T] HalfOpenSet::empty(domain : Domain[T]) -> HalfOpenSet[T] {
  { domain, spans: [], }
}

///|
fn[T] HalfOpenSet::universal(domain : Domain[T]) -> HalfOpenSet[T] {
  { domain, spans: [{ lo: domain.least, hi: None, }], }
}

///|
fn[T] HalfOpenSet::from_bounds(
  domain : Domain[T],
  lo : T,
  hi : T?,
) -> HalfOpenSet[T] {
  let result = HalfOpenSet::empty(domain)
  result.append_span(lo, hi)
  result
}

///|
fn[T] HalfOpenSet::is_empty(self : HalfOpenSet[T]) -> Bool {
  self.spans.is_empty()
}

///|
fn[T : Eq] HalfOpenSet::is_universal(self : HalfOpenSet[T]) -> Bool {
  self.spans.length() == 1 &&
  self.spans[0].lo == self.domain.least &&
  self.spans[0].hi is None
}

///|
fn[T] HalfOpenSet::contains(self : HalfOpenSet[T], x : T) -> Bool {
  let cmp = self.domain.order
  match self.spans.binary_search_by(s => cmp(s.lo, x)) {
    Ok(_) => true
    Err(0) => false
    Err(i) =>
      match self.spans[i - 1].hi {
        None => true
        Some(end) => cmp(x, end) < 0
      }
  }
}

///|
fn[T] HalfOpenSet::min_element(self : HalfOpenSet[T]) -> T? {
  self.spans.get(0).map(s => s.lo)
}

///|
fn[T] HalfOpenSet::max_element(self : HalfOpenSet[T], pred : (T) -> T?) -> T? {
  self.spans.last().bind(s => s.hi.bind(pred))
}

///|
fn[T] Domain::compare_ends(self : Domain[T], a : T?, b : T?) -> Int32 {
  let cmp = self.order
  match (a, b) {
    (None, None) => 0
    (None, _) => 1
    (_, None) => -1
    (Some(x), Some(y)) => cmp(x, y)
  }
}

///|
/// Append in increasing lower-bound order, only to a fresh result.
fn[T] HalfOpenSet::append_span(self : HalfOpenSet[T], lo : T, hi : T?) -> Unit {
  let cmp = self.domain.order
  if hi is Some(end) && cmp(lo, end) >= 0 {
    return
  }
  if self.spans.last() is Some(last) {
    if last.hi is None {
      return
    }
    if last.hi is Some(end) && cmp(lo, end) <= 0 {
      if self.domain.compare_ends(last.hi, hi) < 0 {
        self.spans[self.spans.length() - 1] = { lo: last.lo, hi, }
      }
      return
    }
  }
  self.spans.push({ lo, hi, })
}

///|
fn[T] HalfOpenSet::union(
  self : HalfOpenSet[T],
  other : HalfOpenSet[T],
) -> HalfOpenSet[T] {
  let out = HalfOpenSet::empty(self.domain)
  let cmp = self.domain.order
  let a = self.spans
  let b = other.spans
  let mut i = 0
  let mut j = 0
  while i < a.length() || j < b.length() {
    if j == b.length() || (i < a.length() && cmp(a[i].lo, b[j].lo) <= 0) {
      out.append_span(a[i].lo, a[i].hi)
      i += 1
    } else {
      out.append_span(b[j].lo, b[j].hi)
      j += 1
    }
  }
  out
}

///|
fn[T] HalfOpenSet::intersection(
  self : HalfOpenSet[T],
  other : HalfOpenSet[T],
) -> HalfOpenSet[T] {
  let out = HalfOpenSet::empty(self.domain)
  let cmp = self.domain.order
  let mut i = 0
  let mut j = 0
  while i < self.spans.length() && j < other.spans.length() {
    let a = self.spans[i]
    let b = other.spans[j]
    let d = self.domain.compare_ends(a.hi, b.hi)
    let lo = if cmp(a.lo, b.lo) >= 0 { a.lo } else { b.lo }
    out.append_span(lo, if d <= 0 { a.hi } else { b.hi })
    if d <= 0 {
      i += 1
    }
    if d >= 0 {
      j += 1
    }
  }
  out
}

///|
fn[T] HalfOpenSet::complement(self : HalfOpenSet[T]) -> HalfOpenSet[T] {
  let out = HalfOpenSet::empty(self.domain)
  let mut start = self.domain.least
  for span in self.spans {
    out.append_span(start, Some(span.lo))
    match span.hi {
      Some(end) => start = end
      None => return out
    }
  }
  out.append_span(start, None)
  out
}

///|
fn[T] HalfOpenSet::difference(
  self : HalfOpenSet[T],
  other : HalfOpenSet[T],
) -> HalfOpenSet[T] {
  self.intersection(other.complement())
}

///|
fn[T] HalfOpenSet::is_subset_of(
  self : HalfOpenSet[T],
  other : HalfOpenSet[T],
) -> Bool {
  self.difference(other).is_empty()
}

///|
fn[T] HalfOpenSet::render(
  self : HalfOpenSet[T],
  show : (T) -> String,
) -> String {
  if self.is_empty() {
    return "empty"
  }
  self.spans
  .map(s => {
    let hi = s.hi.map(show).unwrap_or("+inf")
    "[\{show(s.lo)}, \{hi})"
  })
  .join(" | ")
}
