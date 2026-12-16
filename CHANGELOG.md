# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.0] - 2026-12-15

### Changed

- **Breaking change.** Use `@moonsver.Version` and `@moonsver.Range` for
  parsing, precedence and matching. The local implementations and their
  tests have been removed. Parsing now raises `@moonsver.Refused`.
- The module directly depends on `moonbitstack/moonsver@0.2.2` (Apache-2.0).
  It consumes arbitrary-precision versions, comparator sets and the npm,
  Cargo, Ruby and strict grammars. Each branch applies its prerelease
  policy before the branches are combined.

### Added

- `VersionSet` represents releases and prereleases with normalized half-open
  intervals. It provides Boolean operations, inclusion and equivalence,
  attainable extrema and least counterexamples.
- `diff_sets`, `diff_ranges` and `diff_range_strings` report added, removed
  and overlapping sets with witnesses. `analyze_constraints` returns a
  common version or a deletion-minimal conflict in input order.
- `explain` and `explain_str` identify failed comparators and prerelease
  gates. They return the nearest accepted version on each side when it exists.
- The native CLI includes a demo, `intersect`, `diff`, `equiv`, `conflict`,
  `explain` and `help`. CI checks each command's result and rejects an
  invalid range. All 21 black-box tests pass on native and wasm-gc.

## [0.3.2] - 2026-12-15

### Fixed

- `explain` on hyphen/interval branches now reports npm
  prerelease gating when the version is inside the interval
  but gated, instead of claiming it is outside.
- `explain`'s `nearest` is now always an accepted bound
  (exclusive lower bounds are no longer reported).

## [0.3.0] - 2026-12-15

### Added

- Range algebra: `Range::intersection`, `is_subset_of`,
  `is_equivalent_to`, `is_empty`, and normalized
  `Range::to_string`, computed over precedence intervals.
- Explainable matching: `Range::explain` /
  `Version::explain` returning per-comparator rejection
  reasons (including prerelease gating) and the nearest
  accepted bound.
- 17 new black-box tests (53 total).

## [Unreleased]

### Fixed

- With `include_prerelease=true`, partial operands' desugared
  `>=` lower bounds now also take the `-0` form (as in
  node-semver's includePrerelease mode), closing the hole
  where `1.2.0-alpha` satisfied neither `<1.2` nor `>=1.2`.
  Caught by the third review round, which also pointed out
  that the `-0` sentinel regression tests were being silently
  masked by prerelease gating; they now run with the gate off.
- A hyphen range with the hyphen at either end (e.g.
  `- 1.0.0 2.0.0`) now reports 'expected exactly two versions'
  instead of a misleading version-parse error.
- Exclusive upper bounds now use npm's `-0` prerelease sentinel
  (`^1.2.3` := `>=1.2.3 <2.0.0-0`, likewise for tilde ranges,
  partial-version windows and partial hyphen-range ends), so a
  prerelease of the bound version itself (e.g. `2.0.0-alpha.1`)
  no longer slips under the bound. Found by independent review.
- Hyphen ranges with a wildcard low end (`* - 2.0.0`) now
  desugar to `<=2.0.0` as in npm, instead of imposing a
  `>=0.0.0` bound that wrongly rejected `0.0.0-alpha`.
- Hyphen ranges now accept any whitespace run (tabs included)
  around the separating hyphen, not only single spaces.

### Added

- npm prerelease gating: by default a prerelease version now
  only matches a `||` branch that names a prerelease of the
  same core version, exactly like node-semver. The new
  `include_prerelease~` option on `Version::satisfies` and
  `Range::matches` turns the gate off, restoring the previous
  uniform-precedence behaviour. This removes the library's
  last documented semantic simplification.
- Range operands now tolerate one leading `v`
  (`^v1.2.3`, `v1.2 - v2.0.0`), as npm ranges do;
  `Version::parse` stays strict.
- Regression tests pinning the three fixes, plus a test pinning
  that an empty `||` branch matches any version — verified
  node-semver parity (`validRange("1.2.3 ||")` is `"1.2.3||*"`),
  not a bug.
- README support-boundary table now also documents the `-0`
  sentinel, empty `||` branches, and the unsupported `v`
  prefix / `~>` / `>*` / `<*` forms.

## [0.2.0] - 2026-12-06

### Added

- Compiled ranges: `Range::parse` parses a range expression
  once (validating the whole expression up front) and
  `Range::matches` tests versions against it.
  `Version::satisfies` is now implemented on top of them.
- `||` unions in range expressions: a version satisfies the
  expression when it satisfies at least one branch; every
  branch is validated, so a malformed branch fails the whole
  expression even if another branch would have matched.
- Whitespace tolerance between an operator and its version,
  npm-style: `>= 1.0.0`, `^ 1.2.3`, tabs included.
- Trait implementations for `Version`: `Show` (canonical
  rendering, identical output to `to_string`), `Eq`
  (precedence equality, build metadata ignored) and `Compare`
  (SemVer 2.0.0 §11 precedence). These enable the `==` / `!=` /
  `<` / `<=` / `>` / `>=` operators, `Array::sort`, string
  interpolation and other generic algorithms.
- A black-box test suite (`semver_test.mbt`) that exercises
  only the public API as an external consumer would; the demo
  in `cmd/main` additionally covers sorting, compiled ranges,
  unions and AND sets, and CI now runs the demo as a step.

### Fixed

- `^0.0.x` and `^0.0` upper bound: both were capped at
  `<1.0.0`, so `0.1.0` wrongly satisfied `^0.0.x`. Per npm's
  caret table both desugar to `>=0.0.0 <0.1.0`; a regression
  test pins this down.

### Changed

- The number-parsing overflow cap was raised from 100,000,000
  to 2,147,483,646 (Int32 max minus 1), so every accepted
  component still leaves headroom for the +1 arithmetic used
  by range bound computations.
- `RangeOp` is no longer part of the public API; it is a
  private implementation detail of range parsing.

## [0.1.0] - 2026-12-05

### Added

- `Version::parse`: parse `major.minor.patch` with optional
  `-prerelease` and `+build` metadata per SemVer 2.0.0, returning
  `Err` with a human-readable reason for invalid input (leading
  zeros, empty identifiers, illegal characters, overflow).
- `Version::compare` and the `lt` / `le` / `gt` / `ge` helpers:
  precedence ordering exactly as specified in SemVer 2.0.0 §11,
  including prerelease identifier comparison; build metadata is
  ignored for precedence. `equals` (precedence equality) and
  `identical` (including build metadata) are provided as well.
- `Version::to_string` with a guaranteed parse round-trip, and
  `Version::is_prerelease`.
- `Version::satisfies` range checks with npm semver semantics:
  - single comparators: exact, `=`, `>`, `>=`, `<`, `<=`, `^`
    (caret) and `~` (tilde), plus the `*` / `x` wildcard;
  - space-separated AND comparator sets, e.g. `>=1.0.0 <2.0.0`;
  - hyphen ranges, e.g. `1.2.3 - 2.3.4` (inclusive at both ends);
  - partial and wildcard operands: `1`, `1.2`, `1.x`, `1.2.*`,
    including after the comparison operators and `^` / `~`
    (`^1.2`, `~1`), and as hyphen-range endpoints.
  - Remaining simplifications versus full npm semver: no `||`
    unions, and no npm prerelease gating — precedence comparison
    is applied uniformly.
- A runnable demo in `cmd/main` showing parsing (including an
  invalid input), comparison and range checks.
- A white-box test suite (18 tests) covering parsing, the spec's
  precedence chain, build-metadata handling, round-tripping and
  all range forms above.
- GitHub Actions CI (`.github/workflows/test.yml`) running
  `moon fmt --check`, `moon check` and `moon test` on pushes and
  pull requests to `main`.
