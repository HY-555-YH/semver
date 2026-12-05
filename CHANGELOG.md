# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
