# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-24

### Added
- Native Nim Gherkin parser supporting English and French dialects, backgrounds, rules, scenario outlines, data tables, and doc strings.
- Tag-expression compiler and evaluator (`--tags`).
- Native scenario runner and CLI (`runCli`, `--format progress`, `--help`).
- GitHub Actions CI workflow and local `act` Makefile target.
- `make check` target with `.nph.toml` configuration for 8-space `nph-indent` formatting.
- Native runner test suites (`fixture_copies`, `core`, `gherkin`, `tags`, `runner`, `acceptance`, `cli`).

### Changed
- Re-exported `cli` alongside `core` from `cucumber_nim`.
- Examples now compile and run as standalone native binaries without Ruby.
- Consolidated `cuke` Make targets into `examples` and updated CI accordingly.
- Formatted Nim source, example, and test files with 8-space indentation via `nph-indent`.
- Rewrote `README.md` to a minimal overview.
- `--help` displays the executable's own filename instead of hardcoding `native`.
- Duplicate step patterns are preserved and reported as `ambiguous` instead of silently overwriting earlier definitions.
- All `after` hooks now run even if an earlier `after` hook fails, re-raising the first error after cleanup finishes.

### Removed
- **Breaking:** Removed the Cucumber Wire protocol adapter and Ruby server (`server.nim`, `examples/run.rb`, `Gemfile`, `wire.rb`, and `*.wire` files).

## [0.1.0]

### Added
- Initial Nim adapter for the Cucumber Wire protocol.
- Calculator and checkout BDD examples.
