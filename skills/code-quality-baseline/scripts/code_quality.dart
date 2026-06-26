// Bundled helper for the `code-quality-baseline` skill.
//
// Runs the `splendid_code_quality` CLI across a set of Dart files, captures the
// metrics into a structured baseline, and later re-runs them to surface
// complexity creep introduced by a change. Output is text + JSON only — nothing
// here mutates source files.
//
// Usage: normally invoked through the plugin's `flutter-quality` command, which
// resolves splendid_code_quality (globally activating it if missing) and passes
// the right `--runner`:
//
//   flutter-quality check
//   flutter-quality baseline --paths lib/foo.dart lib/bar/ [--from-git origin/master]
//   flutter-quality compare [--fail-on-regression]
//
// It can also be run directly with any Dart SDK (it imports only dart: core libs):
//
//   dart run code_quality.dart baseline --paths lib/ \
//     [--out .context/code-quality] [--runner "dart pub global run splendid_code_quality"] \
//     [--include-generated]
//   dart run code_quality.dart compare [--baseline .context/code-quality/baseline.json] \
//     [--out .context/code-quality] [--runner "..."] [--fail-on-regression]
//
// Regression policy: a file "regresses" when its cyclomatic OR cognitive
// complexity increases — the clearest complexity-creep signals. Halstead,
// inheritance and LOC deltas are reported as context but do not, on their own,
// count as a regression (e.g. LOC legitimately grows when adding a feature).

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

const _defaultOut = '.context/code-quality';
const _defaultRunner = 'dart pub global run splendid_code_quality';
const _metrics = <String>[
  'complexity',
  'cognitive',
  'halstead',
  'inheritance',
  'loc',
];

Future<void> main(List<String> argv) async {
  if (argv.isEmpty) {
    _usage();
    exitCode = 64;
    return;
  }
  final mode = argv.first;
  final args = _parseArgs(argv.skip(1).toList());

  if (mode == 'baseline') {
    await _baseline(args);
  } else if (mode == 'compare') {
    await _compare(args);
  } else if (mode == 'check') {
    await _check(args);
  } else if (mode == '-h' || mode == '--help') {
    _usage();
  } else {
    stderr.writeln('Unknown command: $mode');
    _usage();
    exitCode = 64;
  }
}

void _usage() {
  print('''
code_quality.dart — guard against complexity creep before merging.

Commands:
  check      One-step: diff your changed .dart files (working tree vs a git ref)
             and flag complexity regressions. Use this at the END of a change.
  baseline   Measure the given files and write a baseline (explicit "before").
  compare    Re-measure the baselined files and report deltas + regressions.

check options (the common case — no pre-baseline needed):
  --against <ref>         Git ref to diff against (default: HEAD).
  --paths <p>...          Restrict to these files/dirs instead of auto-detecting changes.
  --runner "<cmd>"        How to invoke the CLI (default: "$_defaultRunner").
  --out <dir>             Output directory (default: $_defaultOut).
  --fail-on-regression    Exit non-zero if any file regressed.

baseline options:
  --paths <p>...          Files and/or directories to measure (.dart only).
  --from-git <ref>        Also include .dart files changed vs <ref> (three-dot diff).
  --out <dir>             Output directory (default: $_defaultOut).
  --runner "<cmd>"        How to invoke the CLI (default: "$_defaultRunner").
  --include-generated     Include generated files (*.g.dart, *.freezed.dart, ...).

compare options:
  --baseline <path>       Baseline JSON (default: <out>/baseline.json).
  --out <dir>             Output directory (default: $_defaultOut).
  --runner "<cmd>"        Override the runner (default: the one recorded in the baseline).
  --fail-on-regression    Exit non-zero if any file regressed.
''');
}

// --- argument parsing -------------------------------------------------------

class Args {
  final List<String> paths = <String>[];
  String? fromGit;
  String out = _defaultOut;
  String runner = _defaultRunner;
  String? baselinePath;
  String? against;
  bool includeGenerated = false;
  bool failOnRegression = false;
}

Args _parseArgs(List<String> tokens) {
  final a = Args();
  var i = 0;
  while (i < tokens.length) {
    final t = tokens[i];
    if (t == '--paths') {
      i++;
      while (i < tokens.length && !tokens[i].startsWith('--')) {
        a.paths.add(tokens[i]);
        i++;
      }
    } else if (t == '--from-git') {
      a.fromGit = _value(tokens, i + 1);
      i += 2;
    } else if (t == '--out') {
      a.out = _value(tokens, i + 1);
      i += 2;
    } else if (t == '--runner') {
      a.runner = _value(tokens, i + 1);
      i += 2;
    } else if (t == '--baseline') {
      a.baselinePath = _value(tokens, i + 1);
      i += 2;
    } else if (t == '--against') {
      a.against = _value(tokens, i + 1);
      i += 2;
    } else if (t == '--include-generated') {
      a.includeGenerated = true;
      i++;
    } else if (t == '--fail-on-regression') {
      a.failOnRegression = true;
      i++;
    } else {
      stderr.writeln('Ignoring unknown argument: $t');
      i++;
    }
  }
  return a;
}

String _value(List<String> tokens, int i) {
  if (i >= tokens.length) {
    stderr.writeln('Missing value for "${tokens[i - 1]}"');
    exit(64);
  }
  return tokens[i];
}

// --- file resolution --------------------------------------------------------

Future<List<String>> _resolveFiles(Args a) async {
  final set = <String>{};
  for (final p in a.paths) {
    final type = FileSystemEntity.typeSync(p);
    if (type == FileSystemEntityType.directory) {
      for (final e in Directory(
        p,
      ).listSync(recursive: true, followLinks: false)) {
        if (e is File && e.path.endsWith('.dart')) set.add(_normalize(e.path));
      }
    } else if (type == FileSystemEntityType.file) {
      if (p.endsWith('.dart')) set.add(_normalize(p));
    } else {
      stderr.writeln('Path not found, skipping: $p');
    }
  }
  if (a.fromGit != null) {
    final res = await Process.run('git', <String>[
      'diff',
      '--name-only',
      '${a.fromGit}...',
    ]);
    if (res.exitCode == 0) {
      for (final line in (res.stdout as String).split('\n')) {
        final f = line.trim();
        if (f.endsWith('.dart') && File(f).existsSync()) set.add(_normalize(f));
      }
    } else {
      stderr.writeln('git diff failed: ${res.stderr}');
    }
  }
  final files =
      set.where((f) => a.includeGenerated || !_isGenerated(f)).toList()..sort();
  return files;
}

bool _isGenerated(String path) =>
    path.endsWith('.g.dart') ||
    path.endsWith('.freezed.dart') ||
    path.endsWith('.gen.dart') ||
    path.endsWith('.config.dart') ||
    path.endsWith('.mocks.dart');

String _normalize(String p) => p.startsWith('./') ? p.substring(2) : p;

// --- measurement ------------------------------------------------------------

Future<ProcessResult> _runMetric(String runner, String metric, String file) {
  final parts = runner
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  final exe = parts.first;
  final args = <String>[...parts.skip(1), metric, file];
  return Process.run(exe, args);
}

Future<Map<String, dynamic>> _measure(String runner, String file) async {
  final outputs = <String, String>{};
  for (final metric in _metrics) {
    final res = await _runMetric(runner, metric, file);
    outputs[metric] = '${res.stdout}\n${res.stderr}';
  }
  return _parseFileMetrics(outputs);
}

Map<String, dynamic> _parseFileMetrics(Map<String, String> out) {
  final errors = <String>[];

  final cyc = _firstInt(
    out['complexity'],
    RegExp(r'Cyclomatic Complexity:\s*(\d+)'),
  );
  if (cyc == null) errors.add('complexity');

  final cog = _firstInt(
    out['cognitive'],
    RegExp(r'Cognitive Complexity:\s*(\d+)'),
  );
  if (cog == null) errors.add('cognitive');

  final vol = _firstNum(out['halstead'], RegExp(r'Volume \(V\):\s*([\d.]+)'));
  final diff = _firstNum(
    out['halstead'],
    RegExp(r'Difficulty \(D\):\s*([\d.]+)'),
  );
  final eff = _firstNum(out['halstead'], RegExp(r'Effort \(E\):\s*([\d.]+)'));
  if (vol == null) errors.add('halstead');

  final depth = _firstInt(
    out['inheritance'],
    RegExp(r'Maximum depth:\s*(\d+)'),
  );
  if (depth == null) errors.add('inheritance');

  final total = _firstInt(out['loc'], RegExp(r'Total lines:\s*(\d+)'));
  final code = _firstInt(out['loc'], RegExp(r'Code lines:\s*(\d+)'));
  final comment = _firstInt(out['loc'], RegExp(r'Comment lines:\s*(\d+)'));
  final blank = _firstInt(out['loc'], RegExp(r'Blank lines:\s*(\d+)'));
  if (code == null) errors.add('loc');

  return <String, dynamic>{
    'cyclomatic': cyc,
    'cognitive': cog,
    'halstead': <String, dynamic>{
      'volume': vol,
      'difficulty': diff,
      'effort': eff,
    },
    'inheritanceDepth': depth,
    'loc': <String, dynamic>{
      'total': total,
      'code': code,
      'comment': comment,
      'blank': blank,
    },
    'errors': errors,
  };
}

int? _firstInt(String? text, RegExp re) {
  if (text == null) return null;
  final m = re.firstMatch(text);
  return m == null ? null : int.tryParse(m.group(1)!);
}

num? _firstNum(String? text, RegExp re) {
  if (text == null) return null;
  final m = re.firstMatch(text);
  return m == null ? null : num.tryParse(m.group(1)!);
}

// --- git / tool metadata ----------------------------------------------------

Future<Map<String, dynamic>> _gitMeta() async {
  Future<String> g(List<String> args) async {
    final r = await Process.run('git', args);
    return r.exitCode == 0 ? (r.stdout as String).trim() : '';
  }

  final branch = await g(<String>['rev-parse', '--abbrev-ref', 'HEAD']);
  final sha = await g(<String>['rev-parse', 'HEAD']);
  final status = await g(<String>['status', '--short']);
  return <String, dynamic>{
    'branch': branch,
    'sha': sha,
    'dirty': status.isNotEmpty,
  };
}

// --- baseline ---------------------------------------------------------------

Future<void> _baseline(Args a) async {
  final files = await _resolveFiles(a);
  if (files.isEmpty) {
    stderr.writeln(
      'No Dart files resolved from --paths/--from-git. Nothing to baseline.',
    );
    exitCode = 1;
    return;
  }
  print('Baselining ${files.length} file(s) with "${a.runner}"...');
  final metrics = <String, dynamic>{};
  for (final f in files) {
    metrics[f] = await _measure(a.runner, f);
    print('  measured $f');
  }
  final data = <String, dynamic>{
    'generatedAt': DateTime.now().toIso8601String(),
    'runner': a.runner,
    'git': await _gitMeta(),
    'files': files,
    'metrics': metrics,
  };
  Directory(a.out).createSync(recursive: true);
  final jsonPath = '${a.out}/baseline.json';
  final mdPath = '${a.out}/baseline.md';
  File(
    jsonPath,
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
  File(mdPath).writeAsStringSync(_baselineMarkdown(data));
  print('\nBaseline written:');
  print('  $jsonPath');
  print('  $mdPath');
  print('\nMake your change, then run the same script with `compare`.');
}

String _baselineMarkdown(Map<String, dynamic> data) {
  final git = data['git'] as Map<String, dynamic>;
  final b = StringBuffer()
    ..writeln('# Code quality baseline')
    ..writeln()
    ..writeln('- Generated: `${data['generatedAt']}`')
    ..writeln(
      '- Branch: `${git['branch']}` @ `${_short(git['sha'])}`'
      '${git['dirty'] == true ? ' _(working tree dirty)_' : ''}',
    )
    ..writeln('- Runner: `${data['runner']}`');
  b
    ..writeln()
    ..writeln(
      '| File | Cyclomatic | Cognitive | Halstead vol | Halstead effort | Inheritance | Code LOC |',
    )
    ..writeln('| --- | ---: | ---: | ---: | ---: | ---: | ---: |');
  final metrics = data['metrics'] as Map<String, dynamic>;
  for (final entry in metrics.entries) {
    final m = entry.value as Map<String, dynamic>;
    final h = m['halstead'] as Map<String, dynamic>;
    final loc = m['loc'] as Map<String, dynamic>;
    b.writeln(
      '| `${entry.key}` | ${_n(m['cyclomatic'] as num?)} | ${_n(m['cognitive'] as num?)} '
      '| ${_n(h['volume'] as num?)} | ${_n(h['effort'] as num?)} '
      '| ${_n(m['inheritanceDepth'] as num?)} | ${_n(loc['code'] as num?)} |',
    );
  }
  b
    ..writeln()
    ..writeln(
      '_Lower is better for every column. After your change, run `compare` to see deltas._',
    );
  return b.toString();
}

// --- compare ----------------------------------------------------------------

Future<void> _compare(Args a) async {
  final baselinePath = a.baselinePath ?? '${a.out}/baseline.json';
  final f = File(baselinePath);
  if (!f.existsSync()) {
    stderr.writeln('No baseline at "$baselinePath". Run `baseline` first.');
    exitCode = 1;
    return;
  }
  final base = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  final runner = a.runner != _defaultRunner
      ? a.runner
      : (base['runner'] as String? ?? _defaultRunner);
  final files = (base['files'] as List).cast<String>();
  final before = base['metrics'] as Map<String, dynamic>;

  print(
    'Comparing ${files.length} file(s) against baseline ($baselinePath)...',
  );
  final after = <String, dynamic>{};
  for (final file in files) {
    after[file] = File(file).existsSync() ? await _measure(runner, file) : null;
    print('  re-measured $file');
  }

  final rows = <_Row>[];
  for (final file in files) {
    rows.add(
      _diffRow(
        file,
        before[file] as Map<String, dynamic>?,
        after[file] as Map<String, dynamic>?,
      ),
    );
  }
  final regressed = rows.where((r) => r.regressed).toList();

  final md = _comparisonMarkdown(base, rows, regressed);
  Directory(a.out).createSync(recursive: true);
  final mdPath = '${a.out}/comparison.md';
  File(mdPath).writeAsStringSync(md);
  print('\n$md');
  print('Comparison written: $mdPath');

  if (regressed.isNotEmpty) {
    print(
      '\n⚠️  Complexity regression in ${regressed.length} file(s): '
      '${regressed.map((r) => r.file).join(', ')}',
    );
    if (a.failOnRegression) exitCode = 1;
  } else {
    print('\n✅ No complexity regression detected.');
  }
}

class _Row {
  _Row(this.file, this.cells, this.regressed, this.note);
  final String file;
  final Map<String, String> cells;
  final bool regressed;
  final String note;
}

_Row _diffRow(
  String file,
  Map<String, dynamic>? before,
  Map<String, dynamic>? after,
) {
  int? bi(Map<String, dynamic>? m, String k) => m == null ? null : m[k] as int?;
  num? bn(Map<String, dynamic>? m, String group, String k) =>
      m == null ? null : (m[group] as Map<String, dynamic>?)?[k] as num?;

  final cycB = bi(before, 'cyclomatic');
  final cycA = bi(after, 'cyclomatic');
  final cogB = bi(before, 'cognitive');
  final cogA = bi(after, 'cognitive');

  final cyclomaticUp = cycA != null && cycB != null && cycA > cycB;
  final cognitiveUp = cogA != null && cogB != null && cogA > cogB;
  final regressed = cyclomaticUp || cognitiveUp;

  final reasons = <String>[];
  if (cyclomaticUp) reasons.add('cyclomatic $cycB→$cycA');
  if (cognitiveUp) reasons.add('cognitive $cogB→$cogA');

  final cells = <String, String>{
    'Cyclomatic': _cmpCell(cycB, cycA),
    'Cognitive': _cmpCell(cogB, cogA),
    'Halstead effort': _cmpCell(
      bn(before, 'halstead', 'effort'),
      bn(after, 'halstead', 'effort'),
    ),
    'Inheritance': _cmpCell(
      bi(before, 'inheritanceDepth'),
      bi(after, 'inheritanceDepth'),
    ),
    'Code LOC': _cmpCell(bn(before, 'loc', 'code'), bn(after, 'loc', 'code')),
  };
  return _Row(file, cells, regressed, reasons.join(', '));
}

String _comparisonMarkdown(
  Map<String, dynamic> base,
  List<_Row> rows,
  List<_Row> regressed,
) {
  final git = base['git'] as Map<String, dynamic>;
  final b = StringBuffer()
    ..writeln('# Code quality comparison')
    ..writeln()
    ..writeln(
      '- Baseline: `${base['generatedAt']}` '
      '(`${git['branch']}` @ `${_short(git['sha'])}`)',
    )
    ..writeln('- Runner: `${base['runner']}`')
    ..writeln()
    ..writeln(
      regressed.isEmpty
          ? '**✅ No complexity regression** — cyclomatic and cognitive complexity did not increase.'
          : '**⚠️ Complexity regression in ${regressed.length} file(s).** Review the flagged files below.',
    )
    ..writeln()
    ..writeln(
      '| File | Cyclomatic | Cognitive | Halstead effort | Inheritance | Code LOC | Regression |',
    )
    ..writeln('| --- | ---: | ---: | ---: | ---: | ---: | --- |');
  for (final r in rows) {
    b.writeln(
      '| `${r.file}` | ${r.cells['Cyclomatic']} | ${r.cells['Cognitive']} '
      '| ${r.cells['Halstead effort']} | ${r.cells['Inheritance']} | ${r.cells['Code LOC']} '
      '| ${r.regressed ? '⚠️ ${r.note}' : '—'} |',
    );
  }
  b
    ..writeln()
    ..writeln(
      '_Cells read `before→after (Δ)`. Lower is better. A regression is flagged only when '
      'cyclomatic or cognitive complexity increases; Halstead/inheritance/LOC deltas are context '
      '(LOC growth is expected when adding functionality)._',
    );
  return b.toString();
}

// --- formatting helpers -----------------------------------------------------

String _cmpCell(num? before, num? after) {
  if (before == null && after == null) return '—';
  if (before == null) return 'new ${_n(after)}';
  if (after == null) return 'removed';
  final d = after - before;
  if (d == 0) return '${_n(before)}→${_n(after)}';
  final sign = d > 0 ? '+' : '';
  return '${_n(before)}→${_n(after)} ($sign${_n(d)})';
}

String _n(num? v) {
  if (v == null) return '—';
  if (v is int || v == v.roundToDouble()) return '${v.round()}';
  return v.toStringAsFixed(2);
}

String _short(Object? sha) {
  final s = '$sha';
  return s.length >= 7 ? s.substring(0, 7) : s;
}

// --- check (one-step: working tree vs a git ref) ----------------------------

Future<void> _check(Args a) async {
  final against = a.against ?? 'HEAD';
  final runner = a.runner;
  final files = a.paths.isNotEmpty
      ? await _resolveFiles(a)
      : await _changedDartFiles(against);
  if (files.isEmpty) {
    print('No changed Dart files vs $against — nothing to check.');
    return;
  }
  print('Checking ${files.length} changed file(s) vs $against...');
  final rows = <_Row>[];
  for (final file in files) {
    final beforeSrc = await _gitShow(against, file);
    final before = beforeSrc == null
        ? null
        : await _measureContent(runner, beforeSrc, file);
    final after = File(file).existsSync() ? await _measure(runner, file) : null;
    rows.add(_diffRow(file, before, after));
    print('  checked $file');
  }
  final regressed = rows.where((r) => r.regressed).toList();

  final md = _checkMarkdown(against, await _headSha(), rows, regressed);
  Directory(a.out).createSync(recursive: true);
  final mdPath = '${a.out}/comparison.md';
  File(mdPath).writeAsStringSync(md);
  print('\n$md');
  print('Comparison written: $mdPath');

  if (regressed.isNotEmpty) {
    print(
      '\n⚠️  Complexity regression in ${regressed.length} file(s): '
      '${regressed.map((r) => r.file).join(', ')}',
    );
    print(
      'Reconsider the solution: try to simplify the flagged file(s) and re-run '
      '`check`. Keep the added complexity only if it is genuinely warranted.',
    );
    if (a.failOnRegression) exitCode = 1;
  } else {
    print('\n✅ No complexity regression vs $against.');
  }
}

Future<List<String>> _changedDartFiles(String against) async {
  final set = <String>{};
  final diff = await Process.run('git', <String>[
    'diff',
    '--name-only',
    against,
  ]);
  if (diff.exitCode == 0) {
    for (final l in (diff.stdout as String).split('\n')) {
      final f = l.trim();
      if (f.endsWith('.dart')) set.add(_normalize(f));
    }
  }
  final untracked = await Process.run('git', <String>[
    'ls-files',
    '--others',
    '--exclude-standard',
  ]);
  if (untracked.exitCode == 0) {
    for (final l in (untracked.stdout as String).split('\n')) {
      final f = l.trim();
      if (f.endsWith('.dart')) set.add(_normalize(f));
    }
  }
  return set.where((f) => !_isGenerated(f) && File(f).existsSync()).toList()
    ..sort();
}

Future<String?> _gitShow(String ref, String path) async {
  final r = await Process.run('git', <String>['show', '$ref:$path']);
  return r.exitCode == 0 ? r.stdout as String : null;
}

Future<String> _headSha() async {
  final r = await Process.run('git', <String>['rev-parse', '--short', 'HEAD']);
  return r.exitCode == 0 ? (r.stdout as String).trim() : '';
}

Future<Map<String, dynamic>> _measureContent(
  String runner,
  String content,
  String origPath,
) async {
  final dir = Directory.systemTemp.createTempSync('cq_before_');
  try {
    final name = origPath.split('/').last;
    final tmp = File('${dir.path}/$name')..writeAsStringSync(content);
    return await _measure(runner, tmp.path);
  } finally {
    dir.deleteSync(recursive: true);
  }
}

String _checkMarkdown(
  String against,
  String headSha,
  List<_Row> rows,
  List<_Row> regressed,
) {
  final b = StringBuffer()
    ..writeln('# Code quality check')
    ..writeln()
    ..writeln(
      '- Comparing working tree vs `$against`'
      '${headSha.isNotEmpty ? ' (@ `$headSha`)' : ''}',
    )
    ..writeln()
    ..writeln(
      regressed.isEmpty
          ? '**✅ No complexity regression** — cyclomatic and cognitive complexity did not increase.'
          : '**⚠️ Complexity regression in ${regressed.length} file(s).** '
                'Reconsider the solution — try to simplify the flagged file(s) below.',
    )
    ..writeln()
    ..writeln(
      '| File | Cyclomatic | Cognitive | Halstead effort | Inheritance | Code LOC | Regression |',
    )
    ..writeln('| --- | ---: | ---: | ---: | ---: | ---: | --- |');
  for (final r in rows) {
    b.writeln(
      '| `${r.file}` | ${r.cells['Cyclomatic']} | ${r.cells['Cognitive']} '
      '| ${r.cells['Halstead effort']} | ${r.cells['Inheritance']} | ${r.cells['Code LOC']} '
      '| ${r.regressed ? '⚠️ ${r.note}' : '—'} |',
    );
  }
  b
    ..writeln()
    ..writeln(
      '_Cells read `before→after (Δ)`. Lower is better. A regression is flagged only when '
      'cyclomatic or cognitive complexity increases; Halstead/inheritance/LOC deltas are context '
      '(LOC growth is expected when adding functionality). New files have no "before" and are not gated._',
    );
  return b.toString();
}
