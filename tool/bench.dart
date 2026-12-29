import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:args/args.dart';
import 'package:create_flutter_app/create_flutter_app.dart';

/// Statistics computed across measured runs of a single microbenchmark.
final class BenchStats {
  final int ops;
  final int runs;
  final double meanMs;
  final double medianMs;
  final double minMs;
  final double maxMs;
  final double opsPerSec;

  const BenchStats({
    required this.ops,
    required this.runs,
    required this.meanMs,
    required this.medianMs,
    required this.minMs,
    required this.maxMs,
    required this.opsPerSec,
  });

  factory BenchStats.fromSamples(int ops, List<double> samplesMs) {
    if (samplesMs.isEmpty) {
      throw ArgumentError.value(samplesMs, 'samplesMs', 'Must not be empty.');
    }
    final sorted = [...samplesMs]..sort();
    final sum = sorted.fold<double>(0, (acc, v) => acc + v);
    final mean = sum / sorted.length;
    final mid = sorted.length ~/ 2;
    final median =
        sorted.length.isOdd
            ? sorted[mid]
            : (sorted[mid - 1] + sorted[mid]) / 2.0;
    final opsPerSec = mean > 0 ? ops / (mean / 1000.0) : 0.0;

    return BenchStats(
      ops: ops,
      runs: sorted.length,
      meanMs: _round3(mean),
      medianMs: _round3(median),
      minMs: _round3(sorted.first),
      maxMs: _round3(sorted.last),
      opsPerSec: _round1(opsPerSec),
    );
  }

  Map<String, Object> toJson() => {
    'ops': ops,
    'runs': runs,
    'meanMs': meanMs,
    'medianMs': medianMs,
    'minMs': minMs,
    'maxMs': maxMs,
    'opsPerSec': opsPerSec,
  };
}

/// Aggregated result for a live end-to-end Flutter scaffolding benchmark.
final class E2eResult {
  final int runs;
  final double totalMs;
  final int processCount;
  final Map<String, double> commandBreakdownMs;
  final double fileGenMs;

  const E2eResult({
    required this.runs,
    required this.totalMs,
    required this.processCount,
    required this.commandBreakdownMs,
    required this.fileGenMs,
  });

  Map<String, Object> toJson() => {
    'runs': runs,
    'totalMs': _round2(totalMs),
    'processCount': processCount,
    'commandBreakdownMs': {
      for (final entry in commandBreakdownMs.entries)
        entry.key: _round2(entry.value),
    },
    'fileGenMs': _round2(fileGenMs),
  };
}

/// Timing decorator around [ProcessRunner] that records exact wall-clock ms
/// spent inside each external command category.
final class _TimingProcessRunner implements ProcessRunner {
  final ProcessRunner _inner;
  final Map<String, double> commandBreakdownMs = {};
  int processCount = 0;

  _TimingProcessRunner(this._inner);

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Duration? timeout,
  }) async {
    final key = _classifyCommand(executable, arguments);
    final sw = Stopwatch()..start();
    try {
      return await _inner.run(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        timeout: timeout,
      );
    } finally {
      sw.stop();
      processCount++;
      final ms = sw.elapsedMicroseconds / 1000.0;
      commandBreakdownMs[key] = (commandBreakdownMs[key] ?? 0.0) + ms;
    }
  }

  static String _classifyCommand(String executable, List<String> arguments) {
    if (executable == 'flutter' && arguments.isNotEmpty) {
      if (arguments.first == 'create') return 'flutter create';
      if (arguments.length >= 2 &&
          arguments[0] == 'pub' &&
          arguments[1] == 'add') {
        return 'flutter pub add';
      }
    }
    if (executable == 'dart' && arguments.isNotEmpty) {
      if (arguments.length >= 2 &&
          arguments[0] == 'run' &&
          arguments[1] == 'build_runner') {
        return 'dart run build_runner';
      }
      if (arguments.first == 'format') return 'dart format';
    }
    final prefix = arguments.take(2).join(' ');
    return prefix.isEmpty ? executable : '$executable $prefix';
  }
}

/// Fast fake [ProcessRunner] used to isolate disk I/O overhead during
/// `scaffold_disk_io` microbenchmarks.
final class _FastFakeProcessRunner implements ProcessRunner {
  static const _pubspecTemplate = '''
name: bench_app
description: Benchmark Flutter project.

flutter:
  uses-material-design: true

  # To add assets to your application, add an assets section, like this:
  # assets:
  #   - images/a_dot_burr.jpeg
''';

  static const _gitignoreTemplate = 'build/\n.dart_tool/\n';

  const _FastFakeProcessRunner();

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Duration? timeout,
  }) async {
    if (executable == 'flutter' &&
        arguments.isNotEmpty &&
        arguments.first == 'create') {
      final projectPath = arguments.last;
      final dir = Directory(projectPath);
      await dir.create(recursive: true);
      await File('$projectPath/pubspec.yaml').writeAsString(_pubspecTemplate);
      await File('$projectPath/.gitignore').writeAsString(_gitignoreTemplate);
    }
    return ProcessResult(0, 0, '', '');
  }
}

final class _E2eProfile {
  final String name;
  final Config Function(String outputDir) buildConfig;

  const _E2eProfile(this.name, this.buildConfig);
}

ArgParser _buildParser() {
  return ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Show this help message and exit.',
    )
    ..addFlag(
      'json',
      negatable: false,
      help: 'Emit pure JSON benchmark report to stdout.',
    )
    ..addFlag(
      'e2e',
      negatable: false,
      help: 'Also run live Flutter E2E scaffolding benchmarks.',
    )
    ..addOption(
      'runs',
      abbr: 'r',
      defaultsTo: '5',
      help: 'Number of measured runs for microbenchmarks.',
    )
    ..addOption(
      'e2e-runs',
      defaultsTo: '1',
      help: 'Number of measured runs for each live E2E profile.',
    )
    ..addOption(
      'compare',
      help:
          'Compare two saved JSON benchmark files: '
          '--compare base.json,head.json or --compare base.json head.json.',
    );
}

void _printUsage(ArgParser parser) {
  stdout.writeln('tool/bench.dart — create_flutter_app benchmark suite\n');
  stdout.writeln(
    'Usage:\n'
    '  dart run tool/bench.dart [options]\n'
    '  dart run tool/bench.dart --compare <base.json> <head.json>\n'
    '  dart run tool/bench.dart --compare <base.json,head.json>\n',
  );
  stdout.writeln('Options:');
  stdout.writeln(parser.usage);
}

double _round1(double v) => (v * 10).roundToDouble() / 10;
double _round2(double v) => (v * 100).roundToDouble() / 100;
double _round3(double v) => (v * 1000).roundToDouble() / 1000;

Future<String?> _resolveGitCommit() async {
  try {
    final result = await Process.run('git', ['rev-parse', '--short', 'HEAD']);
    if (result.exitCode == 0) {
      final hash = result.stdout.toString().trim();
      if (hash.isNotEmpty) return hash;
    }
  } on ProcessException {
    // Git unavailable; leave null.
  }
  return null;
}

int _parsePositiveInt(String raw, String flagName) {
  final value = int.tryParse(raw);
  if (value == null || value < 1) {
    throw FormatException(
      '--$flagName must be a positive integer (got "$raw").',
    );
  }
  return value;
}

List<Config> _all3072Configs() {
  final configs = <Config>[];
  for (final state in StateManagementOption.values) {
    for (final routing in RoutingOption.values) {
      for (final flex in const [false, true]) {
        for (final googleFonts in const [false, true]) {
          for (final storage in const [false, true]) {
            for (final secureStorage in const [false, true]) {
              for (final drift in const [false, true]) {
                for (final sizeUtils in const [false, true]) {
                  for (final dotEnv in const [false, true]) {
                    configs.add(
                      Config(
                        projectName: 'bench_app',
                        stateManagement: state,
                        routing: routing,
                        useFlexColorScheme: flex,
                        useGoogleFonts: googleFonts,
                        createLocalStorageService: storage,
                        createSecureStorageService: secureStorage,
                        useDrift: drift,
                        initializeSizeUtils: sizeUtils,
                        initializeDotEnv: dotEnv,
                      ),
                    );
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  return configs;
}

// Keep a sink value alive across iterations so the VM cannot optimize calls away.
int _benchSink = 0;

Future<BenchStats> _measureSync({
  required int ops,
  required int runs,
  required int Function() body,
  int warmupRuns = 2,
}) async {
  for (var i = 0; i < warmupRuns; i++) {
    _benchSink ^= body();
  }
  final samples = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    _benchSink ^= body();
    sw.stop();
    samples.add(sw.elapsedMicroseconds / 1000.0);
  }
  return BenchStats.fromSamples(ops, samples);
}

Future<BenchStats> _measureAsync({
  required int ops,
  required int runs,
  required Future<int> Function() body,
  int warmupRuns = 1,
}) async {
  for (var i = 0; i < warmupRuns; i++) {
    _benchSink ^= await body();
  }
  final samples = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    _benchSink ^= await body();
    sw.stop();
    samples.add(sw.elapsedMicroseconds / 1000.0);
  }
  return BenchStats.fromSamples(ops, samples);
}

Future<Map<String, BenchStats>> _runMicrobenchmarks({
  required int runs,
  required bool jsonMode,
}) async {
  final results = <String, BenchStats>{};

  void progress(String message) {
    if (!jsonMode) {
      stderr.writeln(message);
    }
  }

  // 1. validate_project_name (50,000 calls)
  const nameSamples = <String>[
    'my_app',
    'cool_flutter_app_2',
    'alpha',
    'MyApp',
    'my-app',
    '1invalid',
    'class',
    'return',
    'con',
    'lpt9',
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    'my app',
    'café',
    'app_🚀',
  ];
  const nameOps = 50000;
  progress('Running microbenchmark: validate_project_name ($nameOps calls)...');
  results['validate_project_name'] = await _measureSync(
    ops: nameOps,
    runs: runs,
    body: () {
      var checksum = 0;
      for (var i = 0; i < nameOps; i++) {
        final err = validateProjectName(nameSamples[i % nameSamples.length]);
        if (err == null) checksum++;
      }
      return checksum;
    },
  );

  // 2. validate_org_and_platforms (50,000 total calls: 25,000 org + 25,000 platforms)
  const orgSamples = <String>[
    'com.example',
    'io.my_org.mobile_2',
    'a.b.c.d.e',
    'invalid',
    'Com.Example',
    'com.1a',
    'com.a-b',
    '.com.a',
    'com.a.',
    'com.my app',
  ];
  const platformSamples = <String>[
    'android,ios',
    'ANDROID, web, android',
    'linux,macos,windows',
    'android,,ios',
    ',web',
    'fuchsia',
    '',
    '   ',
  ];
  const orgPlatformPairs = 25000;
  const orgPlatformOps = orgPlatformPairs * 2;
  progress(
    'Running microbenchmark: validate_org_and_platforms ($orgPlatformOps calls)...',
  );
  results['validate_org_and_platforms'] = await _measureSync(
    ops: orgPlatformOps,
    runs: runs,
    body: () {
      var checksum = 0;
      for (var i = 0; i < orgPlatformPairs; i++) {
        if (validateOrg(orgSamples[i % orgSamples.length]) == null) {
          checksum++;
        }
        final res = validatePlatforms(
          platformSamples[i % platformSamples.length],
        );
        if (res.error == null) checksum += res.platforms!.length;
      }
      return checksum;
    },
  );

  // 3. build_scaffold_plan_all_3072 (3,072 combinations)
  final allConfigs = _all3072Configs();
  progress(
    'Running microbenchmark: build_scaffold_plan_all_3072 (${allConfigs.length} combos)...',
  );
  results['build_scaffold_plan_all_3072'] = await _measureSync(
    ops: allConfigs.length,
    runs: runs,
    body: () {
      var checksum = 0;
      for (var i = 0; i < allConfigs.length; i++) {
        final plan = buildScaffoldPlan(allConfigs[i]);
        checksum += plan.filesToWrite.length + plan.runtimeDependencies.length;
      }
      return checksum;
    },
  );

  // 4. file_patchers (10,000 total calls: 5,000 pubspec + 5,000 gitignore)
  const pubspecSamples = <String>[
    'name: demo\nflutter:\n  uses-material-design: true\n  # assets:\n  #   - img.png\n',
    'name: demo\nflutter:\n  assets:\n    - assets/logo.png\n',
    'name: demo\nflutter:\n  assets:\n    - ".env"\n',
    'name: demo\r\nflutter:\r\n  uses-material-design: true\r\n',
    'name: demo\nflutter:\n  assets: []\n',
    'name: demo\nflutter: # comment\n  generate: true\n\ndependency_overrides:\n  x: ^1.0.0\n',
    'name: demo\n',
  ];
  const gitignoreSamples = <String>[
    'build/\n.dart_tool/\n',
    '# .env\n.env.local\n',
    '.env\n*.env\n',
    '.env\n*.env\n!.env\n',
    '/.env\n*.env\n',
    'build/\r\n.dart_tool/\r\n',
    '',
    'build/\n\n',
  ];
  const patcherPairs = 5000;
  const patcherOps = patcherPairs * 2;
  progress('Running microbenchmark: file_patchers ($patcherOps calls)...');
  results['file_patchers'] = await _measureSync(
    ops: patcherOps,
    runs: runs,
    body: () {
      var checksum = 0;
      for (var i = 0; i < patcherPairs; i++) {
        checksum +=
            addEnvAssetToPubspec(
              pubspecSamples[i % pubspecSamples.length],
            ).length;
        checksum +=
            addEnvToGitignore(
              gitignoreSamples[i % gitignoreSamples.length],
            ).length;
      }
      return checksum;
    },
  );

  // 5. scaffold_disk_io (25 iterations of kitchen-sink scaffoldProject with fake runner)
  const diskIterations = 25;
  progress(
    'Running microbenchmark: scaffold_disk_io ($diskIterations iterations)...',
  );
  final silentLogger = Logger(
    out: StringBuffer(),
    err: StringBuffer(),
    quiet: true,
    noColor: true,
  );
  const fakeRunner = _FastFakeProcessRunner();
  results['scaffold_disk_io'] = await _measureAsync(
    ops: diskIterations,
    runs: runs,
    warmupRuns: 1,
    body: () async {
      var checksum = 0;
      for (var i = 0; i < diskIterations; i++) {
        final tempDir = await Directory.systemTemp.createTemp('cfa_bench_io_');
        try {
          final config = Config(
            projectName: 'kitchen_sink_app',
            outputDirectory: tempDir.path,
            stateManagement: StateManagementOption.riverpodGen,
            routing: RoutingOption.goRouterTyped,
            useFlexColorScheme: true,
            useGoogleFonts: true,
            createLocalStorageService: true,
            createSecureStorageService: true,
            useDrift: true,
            initializeSizeUtils: true,
            initializeDotEnv: true,
          );
          await scaffoldProject(
            config,
            processRunner: fakeRunner,
            logger: silentLogger,
            handleSignals: false,
          );
          checksum += i;
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      }
      return checksum;
    },
  );

  return results;
}

Future<Map<String, E2eResult>> _runE2eBenchmarks({
  required int runs,
  required bool jsonMode,
}) async {
  final profiles = <_E2eProfile>[
    _E2eProfile(
      'minimal',
      (outDir) => Config(
        projectName: 'e2e_minimal',
        outputDirectory: outDir,
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      ),
    ),
    _E2eProfile(
      'rich_no_codegen',
      (outDir) => Config(
        projectName: 'e2e_rich',
        outputDirectory: outDir,
        stateManagement: StateManagementOption.signals,
        routing: RoutingOption.goRouter,
        useFlexColorScheme: true,
        useGoogleFonts: true,
        createLocalStorageService: true,
        createSecureStorageService: true,
        initializeSizeUtils: true,
        initializeDotEnv: true,
      ),
    ),
    _E2eProfile(
      'codegen_autoroute',
      (outDir) => Config(
        projectName: 'e2e_autoroute',
        outputDirectory: outDir,
        stateManagement: StateManagementOption.riverpod,
        routing: RoutingOption.autoRoute,
        useFlexColorScheme: true,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: true,
      ),
    ),
  ];

  final silentLogger = Logger(
    out: StringBuffer(),
    err: StringBuffer(),
    quiet: true,
    noColor: true,
  );
  final results = <String, E2eResult>{};

  for (final profile in profiles) {
    var totalMsSum = 0.0;
    var fileGenMsSum = 0.0;
    var processCountSum = 0;
    final commandSums = <String, double>{};

    for (var run = 0; run < runs; run++) {
      if (!jsonMode) {
        stderr.writeln(
          'Running E2E profile: ${profile.name} (run ${run + 1}/$runs)...',
        );
      }
      final tempDir = await Directory.systemTemp.createTemp(
        'cfa_bench_e2e_${profile.name}_',
      );
      try {
        final timingRunner = _TimingProcessRunner(const SystemProcessRunner());
        final config = profile.buildConfig(tempDir.path);
        final sw = Stopwatch()..start();
        await scaffoldProject(
          config,
          processRunner: timingRunner,
          logger: silentLogger,
          handleSignals: false,
        );
        sw.stop();

        final totalMs = sw.elapsedMicroseconds / 1000.0;
        final cmdSum = timingRunner.commandBreakdownMs.values.fold<double>(
          0.0,
          (acc, v) => acc + v,
        );
        final fileGenMs = math.max(0.0, totalMs - cmdSum);

        totalMsSum += totalMs;
        fileGenMsSum += fileGenMs;
        processCountSum += timingRunner.processCount;
        for (final entry in timingRunner.commandBreakdownMs.entries) {
          commandSums[entry.key] =
              (commandSums[entry.key] ?? 0.0) + entry.value;
        }
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    }

    results[profile.name] = E2eResult(
      runs: runs,
      totalMs: totalMsSum / runs,
      processCount: (processCountSum / runs).round(),
      commandBreakdownMs: {
        for (final entry in commandSums.entries) entry.key: entry.value / runs,
      },
      fileGenMs: fileGenMsSum / runs,
    );
  }

  return results;
}

void _printReport(Map<String, Object?> report) {
  final gitCommit = report['gitCommit'] as String? ?? 'unknown';
  stdout.writeln(
    'Benchmark Report (commit: $gitCommit, runs: ${report['runs']})',
  );
  stdout.writeln('Timestamp: ${report['timestamp']}');
  stdout.writeln('Dart: ${report['dartVersion']}');
  stdout.writeln('');

  final micros = report['microbenchmarks'] as Map<String, Object?>;
  stdout.writeln('Microbenchmarks:');
  final header =
      '  ${'Benchmark'.padRight(30)} ${'Ops'.padLeft(7)} '
      '${'Median'.padLeft(10)} ${'Mean'.padLeft(10)} '
      '${'Min'.padLeft(10)} ${'Max'.padLeft(10)} ${'Ops/s'.padLeft(12)}';
  stdout.writeln(header);
  stdout.writeln('  ${'-' * (header.length - 2)}');

  for (final entry in micros.entries) {
    final stats = entry.value as Map<String, Object?>;
    stdout.writeln(
      '  ${entry.key.padRight(30)} '
      '${'${stats['ops']}'.padLeft(7)} '
      '${'${(stats['medianMs'] as num).toStringAsFixed(3)}ms'.padLeft(10)} '
      '${'${(stats['meanMs'] as num).toStringAsFixed(3)}ms'.padLeft(10)} '
      '${'${(stats['minMs'] as num).toStringAsFixed(3)}ms'.padLeft(10)} '
      '${'${(stats['maxMs'] as num).toStringAsFixed(3)}ms'.padLeft(10)} '
      '${_formatOpsPerSec(stats['opsPerSec'] as num).padLeft(12)}',
    );
  }

  final e2e = report['e2e'] as Map<String, Object?>?;
  if (e2e != null && e2e.isNotEmpty) {
    stdout.writeln('');
    stdout.writeln('Live E2E Benchmarks:');
    final e2eHeader =
        '  ${'Profile'.padRight(20)} ${'Total'.padLeft(10)} '
        '${'Procs'.padLeft(6)} ${'FileGen'.padLeft(10)}  Breakdown';
    stdout.writeln(e2eHeader);
    stdout.writeln('  ${'-' * (e2eHeader.length - 2)}');
    for (final entry in e2e.entries) {
      final data = entry.value as Map<String, Object?>;
      final breakdown = (data['commandBreakdownMs'] as Map<String, Object?>)
          .entries
          .map((e) => '${e.key}=${(e.value as num).toStringAsFixed(0)}ms')
          .join(', ');
      stdout.writeln(
        '  ${entry.key.padRight(20)} '
        '${'${(data['totalMs'] as num).toStringAsFixed(0)}ms'.padLeft(10)} '
        '${'${data['processCount']}'.padLeft(6)} '
        '${'${(data['fileGenMs'] as num).toStringAsFixed(1)}ms'.padLeft(10)}  '
        '$breakdown',
      );
    }
  }
  if (_benchSink == -123456789) {
    stderr.writeln('sink=$_benchSink');
  }
}

String _formatOpsPerSec(num value) {
  if (value >= 1e6) return '${(value / 1e6).toStringAsFixed(2)}M';
  if (value >= 1e3) return '${(value / 1e3).toStringAsFixed(1)}k';
  return value.toStringAsFixed(1);
}

List<String> _resolveComparePaths(String compareOption, List<String> rest) {
  if (compareOption.contains(',')) {
    final parts = compareOption
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (parts.length == 2 && rest.isEmpty) {
      return parts;
    }
  }
  if (rest.length == 1) {
    return [compareOption, rest.first];
  }
  throw const FormatException(
    '--compare expects exactly two JSON files: '
    '--compare base.json,head.json or --compare base.json head.json.',
  );
}

Map<String, Object?> _loadJsonFile(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw FileSystemException('Benchmark file not found', path);
  }
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, Object?>) {
    throw FormatException('Expected a JSON object in "$path".');
  }
  return decoded;
}

Future<int> _runCompare(List<String> paths, {required bool jsonMode}) async {
  final base = _loadJsonFile(paths[0]);
  final head = _loadJsonFile(paths[1]);

  final baseMicro =
      (base['microbenchmarks'] as Map<String, Object?>?) ?? const {};
  final headMicro =
      (head['microbenchmarks'] as Map<String, Object?>?) ?? const {};
  final microNames = {...baseMicro.keys, ...headMicro.keys}.toList()..sort();

  final microDiffs = <Map<String, Object?>>[];
  for (final name in microNames) {
    final b = baseMicro[name] as Map<String, Object?>?;
    final h = headMicro[name] as Map<String, Object?>?;
    if (b == null || h == null) continue;
    final bMed = (b['medianMs'] as num).toDouble();
    final hMed = (h['medianMs'] as num).toDouble();
    final bMean = (b['meanMs'] as num).toDouble();
    final hMean = (h['meanMs'] as num).toDouble();
    final deltaPct = bMed > 0 ? ((hMed - bMed) / bMed) * 100.0 : 0.0;
    final speedup = hMed > 0 ? bMed / hMed : 0.0;
    microDiffs.add({
      'name': name,
      'baseMedianMs': _round3(bMed),
      'headMedianMs': _round3(hMed),
      'baseMeanMs': _round3(bMean),
      'headMeanMs': _round3(hMean),
      'deltaPct': _round2(deltaPct),
      'speedup': _round2(speedup),
    });
  }

  final baseE2e = (base['e2e'] as Map<String, Object?>?) ?? const {};
  final headE2e = (head['e2e'] as Map<String, Object?>?) ?? const {};
  final e2eNames = {...baseE2e.keys, ...headE2e.keys}.toList()..sort();
  final e2eDiffs = <Map<String, Object?>>[];
  for (final name in e2eNames) {
    final b = baseE2e[name] as Map<String, Object?>?;
    final h = headE2e[name] as Map<String, Object?>?;
    if (b == null || h == null) continue;
    final bTotal = (b['totalMs'] as num).toDouble();
    final hTotal = (h['totalMs'] as num).toDouble();
    final deltaPct = bTotal > 0 ? ((hTotal - bTotal) / bTotal) * 100.0 : 0.0;
    final speedup = hTotal > 0 ? bTotal / hTotal : 0.0;
    e2eDiffs.add({
      'profile': name,
      'baseTotalMs': _round2(bTotal),
      'headTotalMs': _round2(hTotal),
      'baseProcessCount': b['processCount'],
      'headProcessCount': h['processCount'],
      'deltaPct': _round2(deltaPct),
      'speedup': _round2(speedup),
    });
  }

  if (jsonMode) {
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'baseline': paths[0],
        'current': paths[1],
        'baselineCommit': base['gitCommit'],
        'currentCommit': head['gitCommit'],
        'microbenchmarks': microDiffs,
        'e2e': e2eDiffs,
      }),
    );
    return 0;
  }

  stdout.writeln(
    'Benchmark Comparison:\n'
    '  baseline: ${paths[0]} (${base['gitCommit'] ?? 'unknown'})\n'
    '  current : ${paths[1]} (${head['gitCommit'] ?? 'unknown'})\n',
  );

  if (microDiffs.isNotEmpty) {
    stdout.writeln('Microbenchmarks (median):');
    final header =
        '  ${'Benchmark'.padRight(30)} ${'Base'.padLeft(10)} '
        '${'Curr'.padLeft(10)} ${'Delta'.padLeft(9)} ${'Speedup'.padLeft(10)}  Verdict';
    stdout.writeln(header);
    stdout.writeln('  ${'-' * (header.length - 2)}');
    for (final d in microDiffs) {
      final deltaPct = (d['deltaPct'] as num).toDouble();
      final speedup = (d['speedup'] as num).toDouble();
      final verdict =
          deltaPct <= -5.0
              ? 'faster'
              : deltaPct >= 5.0
              ? 'slower'
              : '~same';
      final sign = deltaPct > 0 ? '+' : '';
      stdout.writeln(
        '  ${(d['name'] as String).padRight(30)} '
        '${'${(d['baseMedianMs'] as num).toStringAsFixed(3)}ms'.padLeft(10)} '
        '${'${(d['headMedianMs'] as num).toStringAsFixed(3)}ms'.padLeft(10)} '
        '${'$sign${deltaPct.toStringAsFixed(1)}%'.padLeft(9)} '
        '${'${speedup.toStringAsFixed(2)}x'.padLeft(10)}  $verdict',
      );
    }
  } else {
    stdout.writeln('No overlapping microbenchmarks to compare.');
  }

  if (e2eDiffs.isNotEmpty) {
    stdout.writeln('');
    stdout.writeln('Live E2E Benchmarks (total):');
    final header =
        '  ${'Profile'.padRight(20)} ${'Base'.padLeft(10)} '
        '${'Curr'.padLeft(10)} ${'Procs'.padLeft(9)} '
        '${'Delta'.padLeft(9)} ${'Speedup'.padLeft(10)}  Verdict';
    stdout.writeln(header);
    stdout.writeln('  ${'-' * (header.length - 2)}');
    for (final d in e2eDiffs) {
      final deltaPct = (d['deltaPct'] as num).toDouble();
      final speedup = (d['speedup'] as num).toDouble();
      final verdict =
          deltaPct <= -5.0
              ? 'faster'
              : deltaPct >= 5.0
              ? 'slower'
              : '~same';
      final sign = deltaPct > 0 ? '+' : '';
      final procs = '${d['baseProcessCount']}->${d['headProcessCount']}';
      stdout.writeln(
        '  ${(d['profile'] as String).padRight(20)} '
        '${'${(d['baseTotalMs'] as num).toStringAsFixed(0)}ms'.padLeft(10)} '
        '${'${(d['headTotalMs'] as num).toStringAsFixed(0)}ms'.padLeft(10)} '
        '${procs.padLeft(9)} '
        '${'$sign${deltaPct.toStringAsFixed(1)}%'.padLeft(9)} '
        '${'${speedup.toStringAsFixed(2)}x'.padLeft(10)}  $verdict',
      );
    }
  }

  return 0;
}

Future<void> main(List<String> arguments) async {
  final parser = _buildParser();
  late final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}');
    _printUsage(parser);
    exit(64);
  }

  if (args['help'] as bool) {
    _printUsage(parser);
    exit(0);
  }

  final jsonMode = args['json'] as bool;
  final compareOption = args['compare'] as String?;

  if (compareOption != null) {
    try {
      final paths = _resolveComparePaths(compareOption, args.rest);
      exit(await _runCompare(paths, jsonMode: jsonMode));
    } on Object catch (e) {
      stderr.writeln('Error: $e');
      exit(64);
    }
  }

  if (args.rest.isNotEmpty) {
    stderr.writeln('Error: Unexpected arguments: ${args.rest.join(', ')}');
    _printUsage(parser);
    exit(64);
  }

  late final int runs;
  late final int e2eRuns;
  try {
    runs = _parsePositiveInt(args['runs'] as String, 'runs');
    e2eRuns = _parsePositiveInt(args['e2e-runs'] as String, 'e2e-runs');
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}');
    exit(64);
  }

  final runE2e = args['e2e'] as bool;
  final gitCommit = await _resolveGitCommit();
  final micros = await _runMicrobenchmarks(runs: runs, jsonMode: jsonMode);
  final e2e =
      runE2e
          ? await _runE2eBenchmarks(runs: e2eRuns, jsonMode: jsonMode)
          : <String, E2eResult>{};

  final report = <String, Object?>{
    'timestamp': DateTime.now().toUtc().toIso8601String(),
    'dartVersion': Platform.version,
    'gitCommit': gitCommit,
    'runs': runs,
    'microbenchmarks': {
      for (final entry in micros.entries) entry.key: entry.value.toJson(),
    },
    'e2e': {for (final entry in e2e.entries) entry.key: entry.value.toJson()},
  };

  if (jsonMode) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
  } else {
    _printReport(report);
  }
}
