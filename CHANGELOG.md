# Changelog

All notable changes to the **flutter-quality** plugin are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
The current version is the `version` field in [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json) —
that is what Claude Code's marketplace reads to offer an update.

## [Unreleased]

### Added
- Docs: how to use the `flutter-quality` CLI with other agents (Codex, Cursor) or standalone —
  clone the repo, add `bin/` to `PATH`, and wire the check into the agent's instructions file.

## [1.0.0] - 2026-06-30

Initial stable release.

### Added
- `code-quality-baseline` skill — at the end of a Dart change, diffs the cyclomatic and cognitive
  complexity of changed `.dart` files against git and flags regressions before a PR, then closes the
  loop by reporting how complexity dropped once simplified.
- `bin/flutter-quality` launcher — picks `fvm` or plain `dart`, activates `splendid_code_quality`
  globally on first use (no `pubspec.yaml` change needed in consuming repos), and forwards
  `check` / `baseline` / `compare` to the bundled helper, with a `cli` passthrough to the raw analyzer.
- Bundled Dart orchestrator (`skills/code-quality-baseline/scripts/code_quality.dart`) — measures five
  metrics per changed file (cyclomatic, cognitive, Halstead, inheritance, LOC), writes
  `.context/code-quality/comparison.md`, and supports `--against`, `--paths`, and `--fail-on-regression`.
- Marketplace listing (`.claude-plugin/marketplace.json`) and install/usage docs (`README.md`).
- Third-party attribution — `THIRD_PARTY_LICENSES.md` plus a README notice crediting
  `splendid_code_quality` (MIT, © Splendid Endeavors), which the plugin installs from pub.dev at runtime.

[Unreleased]: https://github.com/ddikman/flutter-code-quality-plugin/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/ddikman/flutter-code-quality-plugin/releases/tag/v1.0.0
