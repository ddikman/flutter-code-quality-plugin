# flutter-quality — plugin development guide

This repo **is a Claude Code plugin**, not an app. When you change it, keep the version and the
changelog in sync — that pair is the only way consumers find out an update exists (the marketplace
reads `version` from `.claude-plugin/plugin.json`).

> Note: the `code-quality-baseline` skill in this repo runs against **consuming** Dart projects, not
> against this plugin. The rule below is for **agents editing this plugin repo** — it does not belong in
> any `SKILL.md`.

## Whenever you change the plugin

If you touch anything a user can observe — `bin/flutter-quality`, the Dart helper
(`skills/code-quality-baseline/scripts/code_quality.dart`), a `SKILL.md`, or the plugin metadata —
then **before you finish the change**:

1. **Add a changelog entry** under `## [Unreleased]` in [`CHANGELOG.md`](CHANGELOG.md), in the right
   group — `Added` / `Changed` / `Fixed` / `Removed`. One line per user-visible change, in plain
   language describing the effect, not the diff.
2. **Bump `version` in [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json)** per
   [semver](https://semver.org):
   - **patch** (`0.1.0 → 0.1.1`) — bug fix, no change to commands/flags/output.
   - **minor** (`0.1.0 → 0.2.0`) — new capability, backward compatible.
   - **major** (`0.1.0 → 1.0.0`) — breaking change to a command, flag, or output shape.

Pure-internal edits a user could never notice (a comment typo, refactor with identical behavior) don't
need a bump — but if it's user-facing at all, it gets a changelog line.

`version` lives **only** in `plugin.json` — don't duplicate it into `marketplace.json`. One source of truth.

## Cutting a release

1. Rename the `## [Unreleased]` heading in `CHANGELOG.md` to `## [x.y.z] - YYYY-MM-DD` and add a fresh
   empty `## [Unreleased]` above it. Update the compare/tag links at the bottom.
2. Confirm `version` in `plugin.json` equals `x.y.z`.
3. Commit, tag `vx.y.z`, and push. The marketplace picks up the new `version` from `plugin.json`.

## Layout

- `.claude-plugin/plugin.json` — manifest; **`version` is the source of truth for updates**.
- `.claude-plugin/marketplace.json` — marketplace listing (no version here).
- `bin/flutter-quality` — launcher added to Claude's Bash `PATH` while the plugin is enabled.
- `skills/code-quality-baseline/` — the skill: `SKILL.md` + bundled Dart helper.
- `CHANGELOG.md` — keep current with every user-visible change.
