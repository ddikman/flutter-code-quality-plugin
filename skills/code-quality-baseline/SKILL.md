---
name: code-quality-baseline
description: Guard against complexity creep at the END of a change. After implementing or refactoring Dart code — and as part of the repo's "before opening a PR" checklist — run this to diff the cyclomatic/cognitive complexity of your changed files against git and flag regressions, so you reconsider and simplify an over-complex solution before it merges. Use whenever finishing a change, reviewing your own diff, or when the user asks "did my change increase complexity?", "is this more complex now?", "check the complexity of my change", "did this refactor make it worse?", or "baseline code quality before/after". Runs splendid_code_quality metrics via a bundled Dart helper, writes results to .context/code-quality/, and — when complexity regresses — prompts a simpler solution rather than just logging a number, then reports back to the user how the fix reduced complexity.
---

# Code quality guard (complexity creep)

The point of this skill is a **feedback loop**: at the end of a change, measure whether the change made the
code measurably harder to understand, and if so, **reconsider the solution and try to simplify it** before
opening a PR. A flagged regression is a prompt to do better — not a number to log and move on; and when
you act on it and the complexity drops, show the user what simplifying bought (see "Close the loop" below).

Powered by [`splendid_code_quality`](https://pub.dev/packages/splendid_code_quality) — **activated globally
on first run via the Dart CLI, so no project needs it in its `pubspec.yaml`** — and a bundled Dart helper,
both driven by the plugin's `flutter-quality` command. The helper runs five metrics per file (cyclomatic,
cognitive, Halstead, inheritance, LOC); **lower is better** for all of them. It only reads code and writes to
the gitignored `.context/` — it never edits source. For the raw `splendid_code_quality` CLI (the individual
metric commands and the HTML `report`) when you don't need the diff, run `flutter-quality cli <args>` — e.g.
`flutter-quality cli complexity lib/` or `flutter-quality cli report lib/ -o report.html`.

## The one-step check (use this at the end of a change)

Once a change is implemented, run from the repo root:

```bash
flutter-quality check
```

This auto-detects your changed `.dart` files (working tree vs `HEAD`), measures each file's "before" (from
git) and "after" (working tree), prints a `before→after (Δ)` table, writes
`.context/code-quality/comparison.md`, and **flags a regression when cyclomatic or cognitive complexity
increased**. No pre-baseline is needed — the "before" comes from git.

Options: `--against <ref>` to diff against something other than `HEAD` (e.g. `origin/master`); `--paths
<files/dirs>` to scope explicitly; `--fail-on-regression` to exit non-zero (for a scripted gate). If you
changed no Dart files, it says so and does nothing.

## When a regression is flagged — reconsider the solution

This is the whole point. A ⚠️ means the change raised cyclomatic or cognitive complexity. Step back rather
than tick a box:

1. Look at the flagged file and the specific increase (e.g. `cognitive 0→12`).
2. Decide whether the added complexity is **essential** (a genuinely new branch / edge case) or
   **incidental** — deep nesting, a long if/else chain, a sprawling function that could be a lookup table,
   early returns, a small helper, or a clearer control structure.
3. If it's incidental, **refactor to simplify without changing behavior**, then run `check` again to
   confirm the number dropped — then **tell the user how you simplified it** (see "Close the loop" below).
4. If the complexity is genuinely warranted, keep it — and state briefly **why**, so the reviewer sees it
   was a conscious call.

The goal isn't to force every number back to baseline (adding a feature legitimately adds some) — it's to
make sure you didn't leave *avoidable* complexity behind.

## Close the loop — show the user how complexity dropped

The script only knows the *numbers* — it can't see *how* you simplified. So when the guard actually helped
(you simplified a flagged file and `check` confirms the drop, or your change lands with complexity *lower*
than the `before`), write the user a **short message** that makes the win visible. Pull the numbers from
the comparison table; the "how" is whatever you changed:

- **A one-line headline** naming the file(s) and the drop, quoted from the table — e.g.
  `lib/checkout/pricing.dart: cognitive 21→8, cyclomatic 11→6`.
- **A brief bullet list of how you did it** — one bullet per concrete simplification, ~3–5 at most.

Example:

> 🧹 **Complexity guard flagged `lib/checkout/pricing.dart`; I simplified it — cognitive 21→8, cyclomatic 11→6:**
> - Replaced the nested discount if/else chain with a `const` rate lookup map
> - Extracted `_applyCoupon()` so the main path reads top-to-bottom
> - Dropped a redundant null-guard the caller already handles

Keep it to a few bullets — it's a summary, not a changelog. This is the payoff of the loop: the user sees
that the guard caught avoidable complexity and exactly what removing it bought, not just a number that
moved. If you weighed the complexity and decided it was warranted (step 4 above), say *that* instead — in
one line, so the reviewer sees it was a conscious call.

## Interpreting the results

Lower is better for every metric. The regression flag fires only on **cyclomatic or cognitive complexity** —
the clearest "harder to understand" signals. The rest is context:

- **Halstead effort** rising with complexity reinforces the concern; alone it's usually minor.
- **Inheritance depth** increasing is worth a glance.
- **Code LOC** growing is *expected* when adding functionality — not a problem by itself, but ballooning
  LOC on a pure refactor is a smell.

Note: `splendid_code_quality`'s cognitive-complexity number uses its own calculation and can differ from the
textbook SonarSource value — so treat it as a **consistent relative signal** (did my change move it, and by
how much), not an absolute truth. Cyclomatic complexity is the standard McCabe count.

## Explicit baseline / compare (optional two-phase)

When you want a fixed "before" that isn't in git — e.g. you're about to start and want to snapshot the
current (possibly uncommitted) state — use the two-phase flow instead:

```bash
# before the change:
flutter-quality baseline --paths <files-or-dirs>
# after the change:
flutter-quality compare
```

`baseline` writes `.context/code-quality/baseline.{json,md}`; `compare` re-measures the same files and diffs
them. Same regression rule and output as `check`.

## Why these rules

- **Run it at the end, automatically.** A guard you must remember to run *before* starting won't get run.
  `check` derives the "before" from git so it works as the last step of any change — which is why a
  consuming repo's `AGENTS.md` / `CLAUDE.md` "Before opening a PR" checklist should call it (see the plugin
  README for the snippet).
- **Flag, then reconsider — don't just report.** The value is catching avoidable complexity while you're
  still in the change and can fix it cheaply, instead of discovering it at review.
- **Then show the win.** Once you've simplified, a short summary to the user — the file, the drop, and how
  — makes the guard's value visible and confirms the loop actually closed, instead of the fix vanishing
  into a diff.
- **A bundled helper, not ad-hoc commands.** `splendid_code_quality` prints plain text and has no JSON
  output, so the helper parses it into a consistent structure — two runs are then actually comparable.
- **Scope to the diff.** The deltas are only meaningful where code changed, so the helper limits itself to
  your changed files.
