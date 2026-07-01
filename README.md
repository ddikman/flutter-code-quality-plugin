# flutter-quality

A Claude Code plugin that guards Flutter/Dart code against **complexity creep**. At the end of a
change it diffs the cyclomatic and cognitive complexity of your changed `.dart` files against git and
flags regressions — so you reconsider and simplify an over-complex solution *before* it merges, rather
than discovering it at review.

It's a feedback loop, not a dashboard: a flagged regression is a prompt to do better, not a number to
log and move on. And when you act on a flag and the complexity drops, the skill closes the loop by
reporting the win back — the file, the before→after drop, and a short bullet summary of how it was
simplified — so the value is visible instead of vanishing into a diff.

![Example flutter-quality report: a before→after table of cyclomatic, cognitive, Halstead, inheritance and LOC for each changed file, above a short write-up of how the flagged complexity was simplified](examples/complexity-1.png)

Under the hood it runs [`splendid_code_quality`](https://pub.dev/packages/splendid_code_quality). The
plugin **activates that analyzer globally on first use via the Dart CLI**, so no project needs to add
it to `pubspec.yaml`.

## Requirements

- A Dart / Flutter SDK on `PATH`. [`fvm`](https://fvm.app) is auto-detected and preferred when the repo
  uses it (`.fvmrc` / `.fvm/`); otherwise plain `dart` is used.
- `splendid_code_quality` is installed automatically the first time you run the command
  (`dart pub global activate splendid_code_quality`). Nothing to add to any project.

## Install

Add the marketplace and install the plugin (once, at user scope → available in every repo):

```bash
claude plugin marketplace add ddikman/flutter-code-quality-plugin
claude plugin install flutter-quality@flutter-tooling
```

Or wire it into a repo for the whole team via `.claude/settings.json` (committed), so collaborators are
prompted to install it when they trust the project:

```json
{
  "extraKnownMarketplaces": {
    "flutter-tooling": {
      "source": { "source": "github", "repo": "ddikman/flutter-code-quality-plugin" }
    }
  },
  "enabledPlugins": {
    "flutter-quality@flutter-tooling": true
  }
}
```

## Use

Once installed, Claude invokes the skill automatically when you finish a Dart change. You can also:

- Run the check directly at the end of a change, from the repo root:

  ```bash
  flutter-quality check
  ```

  It prints a `before→after (Δ)` table, writes `.context/code-quality/comparison.md`, and flags a ⚠️
  when cyclomatic or cognitive complexity increased. Useful options: `--against <ref>`, `--paths
  <files/dirs>`, `--fail-on-regression`. Results land under `.context/` — add `.context/` to the
  consuming repo's `.gitignore`.

- Invoke the skill explicitly: `/flutter-quality:code-quality-baseline`.
- Snapshot/compare explicitly: `flutter-quality baseline --paths <dirs>` then `flutter-quality compare`.
- Run the raw analyzer: `flutter-quality cli complexity lib/`, `flutter-quality cli report lib/ -o report.html`.

See [`skills/code-quality-baseline/SKILL.md`](skills/code-quality-baseline/SKILL.md) for the full
workflow and the "when a regression is flagged, simplify" guidance.

## Use it with Codex, Cursor, or any agent

The plugin *packaging* — the marketplace listing and the auto-loading skill — is specific to Claude Code.
The `flutter-quality` command it wraps, though, is an ordinary CLI that works with any coding agent (or on
its own):

1. **Clone the repo and add its `bin/` to your `PATH`.** The launcher locates its bundled Dart helper
   relative to the repo, so add the *directory* — don't copy or symlink the single file, or it won't find
   the helper:

   ```bash
   git clone https://github.com/ddikman/flutter-code-quality-plugin.git
   # persist by adding this to ~/.zshrc or ~/.bashrc:
   export PATH="$PATH:$(pwd)/flutter-code-quality-plugin/bin"
   ```

   You still need a Dart/Flutter SDK on `PATH` (see [Requirements](#requirements)); the analyzer installs
   itself on first run.

2. **Point your agent at it** by adding the "Before opening a PR" snippet from the **Activate it in
   another repo's `AGENTS.md` / `CLAUDE.md`** section (just below) to that agent's instructions file:

   - **Codex** — a root `AGENTS.md` (or `~/.codex/AGENTS.md` to apply it in every project).
   - **Cursor** — a rule under `.cursor/rules/` (e.g. `flutter-quality.mdc`), or a root `AGENTS.md`.

The snippet just tells the agent to run `flutter-quality check` after it changes Dart code — the same
behavior Claude Code gets from the skill. And because it's a plain CLI, you can run `flutter-quality
check` yourself or drop it into a pre-commit hook or CI step, no agent required.

## Activate it in another repo's `AGENTS.md` / `CLAUDE.md`

Installing the plugin is enough for Claude to use the skill on its own. To make it a deterministic gate,
add this line to the consuming repo's "Before opening a PR" checklist:

```markdown
- **Check complexity before opening a PR.** After changing Dart code, run `flutter-quality check`
  (from the flutter-quality plugin). It diffs cyclomatic/cognitive complexity of your changed files
  against `HEAD`; if it flags a regression, simplify and re-run rather than merging the extra
  complexity. Equivalent skill: `/flutter-quality:code-quality-baseline`.
```

## How it works

- `bin/flutter-quality` — a small launcher (added to Claude's Bash `PATH` while the plugin is enabled).
  It picks the Dart launcher (fvm → dart), ensures `splendid_code_quality` is activated globally
  (installing it once if missing), then forwards to the helper.
- `skills/code-quality-baseline/scripts/code_quality.dart` — the orchestrator. It auto-detects changed
  `.dart` files, measures "before" (from git) and "after" (working tree) across five metrics, and
  reports the diff. It only reads code and writes to the gitignored `.context/` — it never edits source.

## Versioning & changelog

The plugin is versioned with [semver](https://semver.org); the current version is the `version` field
in [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json), which is what Claude Code's marketplace
reads to offer an update. Every user-visible change is recorded in [`CHANGELOG.md`](CHANGELOG.md). If
you're modifying the plugin, [`CLAUDE.md`](CLAUDE.md) describes the "bump the version + add a changelog
entry" workflow to follow before finishing a change.

## License

MIT — see [`LICENSE`](LICENSE). Copyright © 2026 David Dikman.

This plugin bundles no third-party code; it installs
[`splendid_code_quality`](https://pub.dev/packages/splendid_code_quality) (MIT, © Splendid Endeavors)
from pub.dev at runtime, so that package's license ships with it. See
[`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) for the full notice.
