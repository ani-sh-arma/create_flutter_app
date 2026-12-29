import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:create_flutter_app/create_flutter_app.dart';

final class _EvalFailure {
  final String check;
  final String message;

  const _EvalFailure(this.check, this.message);

  Map<String, String> toJson() => {'check': check, 'message': message};
}

final class _SuiteResult {
  final String name;
  int passed = 0;
  int failed = 0;
  final List<_EvalFailure> failures = [];

  _SuiteResult(this.name);

  int get total => passed + failed;

  void pass() => passed++;

  void fail(String check, String message) {
    failed++;
    failures.add(_EvalFailure(check, message));
  }

  void check(String label, bool condition, String failureMessage) {
    if (condition) {
      pass();
    } else {
      fail(label, failureMessage);
    }
  }

  Future<void> checkThrows<T extends Object>(
    String label,
    Future<void> Function() action, {
    bool Function(T error)? predicate,
    String? failureMessage,
  }) async {
    try {
      await action();
      fail(label, failureMessage ?? 'Expected $T to be thrown, but succeeded.');
    } on T catch (e) {
      if (predicate == null || predicate(e)) {
        pass();
      } else {
        fail(label, failureMessage ?? 'Unexpected $T: $e');
      }
    } on Object catch (e) {
      fail(label, 'Expected $T, but threw ${e.runtimeType}: $e');
    }
  }

  Map<String, Object> toJson() => {
    'name': name,
    'passed': passed,
    'failed': failed,
    'total': total,
    'failures': [for (final f in failures) f.toJson()],
  };
}

final class _FakeProcessRunner implements ProcessRunner {
  final Future<ProcessResult> Function(
    String executable,
    List<String> arguments,
    String? workingDirectory,
  )
  onRun;

  _FakeProcessRunner(this.onRun);

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Duration? timeout,
  }) => onRun(executable, arguments, workingDirectory);
}

Future<void> _simulateFlutterCreate(String projectPath) async {
  final dir = Directory(projectPath);
  await dir.create(recursive: true);
  await File('$projectPath/pubspec.yaml').writeAsString('''
name: eval_app
description: Evaluation Flutter project.

flutter:
  uses-material-design: true

  # assets:
  #   - images/a_dot_burr.jpeg
''');
  await File('$projectPath/.gitignore').writeAsString('build/\n.dart_tool/\n');
}

StdPromptIO _makePromptIO(
  List<String?> inputs, {
  StringBuffer? out,
  StringBuffer? err,
  bool isInteractive = true,
}) {
  var index = 0;
  return StdPromptIO(
    readLine: () => index >= inputs.length ? null : inputs[index++],
    out: out ?? StringBuffer(),
    err: err ?? StringBuffer(),
    isInteractive: isInteractive,
  );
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
                        projectName: 'eval_app',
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

const _dartKeywords = <String>[
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'with',
  'while',
  'yield',
];

String _comboLabel(Config c) =>
    'state=${c.stateManagement.name},routing=${c.routing.name},'
    'flex=${c.useFlexColorScheme},fonts=${c.useGoogleFonts},'
    'local=${c.createLocalStorageService},secure=${c.createSecureStorageService},'
    'drift=${c.useDrift},size=${c.initializeSizeUtils},env=${c.initializeDotEnv}';

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Suite 1: Matrix Invariants (3,072 combinations)
// ---------------------------------------------------------------------------
_SuiteResult _evalMatrixInvariants(List<Config> combos) {
  final suite = _SuiteResult('Matrix Invariants (3,072 combos)');
  final importRegex = RegExp(r'''^import\s+['"]([^'"]+)['"]''');

  for (final config in combos) {
    final label = _comboLabel(config);
    final plan = buildScaffoldPlan(config);
    String? error;

    // 1. Placeholder-free output & canonical import grouping/ordering & no duplicates.
    for (final entry in plan.filesToWrite.entries) {
      if (entry.value.contains('{{') || entry.value.contains('}}')) {
        error = 'Unresolved placeholder in ${entry.key}';
        break;
      }
      if (!entry.key.endsWith('.dart')) continue;

      final uris = <String>[];
      final seen = <String>{};
      for (final line in entry.value.split('\n')) {
        final match = importRegex.firstMatch(line);
        if (match == null) continue;
        final uri = match.group(1)!;
        if (!seen.add(uri)) {
          error = 'Duplicate import "$uri" in ${entry.key}';
          break;
        }
        uris.add(uri);
      }
      if (error != null) break;

      final dartImports = <String>[];
      final pkgImports = <String>[];
      final relImports = <String>[];
      for (final uri in uris) {
        if (uri.startsWith('dart:')) {
          dartImports.add(uri);
        } else if (uri.startsWith('package:')) {
          pkgImports.add(uri);
        } else {
          relImports.add(uri);
        }
      }
      final canonical = <String>[
        ...([...dartImports]..sort()),
        ...([...pkgImports]..sort()),
        ...([...relImports]..sort()),
      ];
      if (!_listEquals(uris, canonical)) {
        error = 'Non-canonical import ordering in ${entry.key}: $uris';
        break;
      }
    }

    // 2. Deduplicated dependencies & build_runner.
    if (error == null) {
      final buildRunnerCount =
          plan.devDependencies
              .where((d) => d.startsWith('build_runner'))
              .length;
      final expectedCodegen =
          config.stateManagement == StateManagementOption.riverpodGen ||
          config.routing == RoutingOption.goRouterTyped ||
          config.routing == RoutingOption.autoRoute ||
          config.useDrift;
      if (plan.runsBuildRunner != expectedCodegen) {
        error =
            'runsBuildRunner=${plan.runsBuildRunner}, expected $expectedCodegen';
      } else if (expectedCodegen && buildRunnerCount != 1) {
        error = 'Expected exactly 1 build_runner dep, got $buildRunnerCount';
      } else if (!expectedCodegen && buildRunnerCount != 0) {
        error = 'Unexpected build_runner dep when codegen disabled';
      } else if (plan.runtimeDependencies.toSet().length !=
          plan.runtimeDependencies.length) {
        error = 'Duplicate runtime dependency: ${plan.runtimeDependencies}';
      } else if (plan.devDependencies.toSet().length !=
          plan.devDependencies.length) {
        error = 'Duplicate dev dependency: ${plan.devDependencies}';
      }
    }

    // 3. Exact .gitkeep discipline.
    if (error == null) {
      final expectedEmpty = <String>[
        for (final dir in plan.standardDirectories)
          if (!plan.filesToWrite.keys.any((path) => path.startsWith('$dir/')))
            dir,
      ];
      if (!_listEquals(plan.emptyDirectoriesForGitkeep, expectedEmpty)) {
        error =
            'Unexpected .gitkeep dirs: ${plan.emptyDirectoriesForGitkeep} != $expectedEmpty';
      }
    }

    // 4. ScaffoldPlan consistency.
    if (error == null) {
      final expectedModify =
          config.initializeDotEnv
              ? const ['pubspec.yaml', '.gitignore']
              : const <String>[];
      if (!_listEquals(plan.filesToModify, expectedModify)) {
        error = 'Unexpected filesToModify: ${plan.filesToModify}';
      } else if (!plan.filesToWrite.containsKey('lib/main.dart') ||
          !plan.filesToWrite.containsKey('lib/home_page.dart') ||
          !plan.filesToWrite.containsKey('test/widget_test.dart')) {
        error = 'Missing required core generated file';
      } else if (config.initializeDotEnv &&
          (!plan.filesToWrite.containsKey('.env') ||
              !plan.filesToWrite.containsKey('.env.example'))) {
        error = 'Missing .env / .env.example when initializeDotEnv is true';
      } else if (config.useDrift &&
          !plan.filesToWrite.containsKey('lib/database/app_database.dart')) {
        error = 'Missing lib/database/app_database.dart when useDrift is true';
      } else if ((config.useFlexColorScheme || config.useGoogleFonts) &&
          !plan.filesToWrite.containsKey('lib/constants/theme.dart')) {
        error = 'Missing lib/constants/theme.dart when theme option enabled';
      }
    }

    if (error == null) {
      suite.pass();
    } else {
      suite.fail(label, error);
    }
  }

  return suite;
}

// ---------------------------------------------------------------------------
// Suite 2: Dart Syntax Validity (all unique generated .dart files)
// ---------------------------------------------------------------------------
Future<_SuiteResult> _evalDartSyntaxValidity(List<Config> combos) async {
  final suite = _SuiteResult('Dart Syntax Validity (unique .dart files)');
  final tempDir = await Directory.systemTemp.createTemp('cfa_eval_syntax_');
  try {
    final uniqueFiles = <String, String>{};
    var idx = 0;
    for (final config in combos) {
      final plan = buildScaffoldPlan(config);
      for (final entry in plan.filesToWrite.entries) {
        if (!entry.key.endsWith('.dart')) continue;
        final key = '${entry.key}\u0000${entry.value}';
        if (uniqueFiles.containsKey(key)) continue;
        final rel = 'u_${(idx++).toString().padLeft(4, '0')}/${entry.key}';
        uniqueFiles[key] = rel;
        final file = File('${tempDir.path}/$rel');
        await file.parent.create(recursive: true);
        await file.writeAsString(entry.value);
      }
    }

    final result = await Process.run(Platform.resolvedExecutable, [
      'format',
      '--output=none',
      tempDir.path,
    ]);
    if (result.exitCode == 0) {
      for (var i = 0; i < idx; i++) {
        suite.pass();
      }
    } else {
      suite.fail(
        'dart format --output=none ($idx unique files)',
        'exitCode=${result.exitCode}\nstdout=${result.stdout}\nstderr=${result.stderr}',
      );
    }
  } finally {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  }
  return suite;
}

// ---------------------------------------------------------------------------
// Suite 3: Adversarial & Weird Edge-Case Battery
// ---------------------------------------------------------------------------
Future<_SuiteResult> _evalAdversarialEdgeCases() async {
  final suite = _SuiteResult('Adversarial & Edge-Case Battery');

  // --- Weird project names ---
  const rejectedNames = <String, String>{
    'unicode emoji': 'app_🚀',
    'unicode accent': 'café',
    'null byte': 'app\x00name',
    'traversal dotdot': '../evil',
    'forward slash': 'a/b',
    'backslash': r'a\b',
    'leading/trailing spaces': ' my_app ',
    'leading underscore': '_leading',
    'double underscore': '__',
    'win CON': 'CON',
    'win nul': 'nul',
    'win com1': 'com1',
    'win lpt9': 'lpt9',
    'win PRN': 'Prn',
    'win AUX': 'AUX',
    'empty': '',
    'spaces': 'my app',
    'dashes': 'my-app',
    'leading digit': '1app',
  };
  for (final entry in rejectedNames.entries) {
    final err = validateProjectName(entry.value);
    suite.check(
      'name rejected (${entry.key})',
      err != null,
      'Expected "${entry.value}" to be rejected',
    );
  }

  suite.check(
    'name length 64 accepted',
    validateProjectName('a' * 64) == null,
    'Expected 64-char name to be accepted',
  );
  suite.check(
    'name length 65 rejected',
    validateProjectName('a' * 65) != null,
    'Expected 65-char name to be rejected',
  );

  for (final kw in _dartKeywords) {
    suite.check(
      'dart keyword rejected ($kw)',
      validateProjectName(kw) != null,
      'Expected Dart keyword "$kw" to be rejected',
    );
  }

  // All package self-collisions (covers all 14+ / 19 supported packages).
  const collisionCases = <(String, List<String>)>[
    ('provider', ['--state-management', 'provider']),
    ('flutter_riverpod', ['--state-management', 'riverpod']),
    ('riverpod_annotation', ['--state-management', 'riverpod-gen']),
    ('riverpod_generator', ['--state-management', 'riverpod_gen']),
    ('flutter_bloc', ['--state-management', 'bloc']),
    ('signals_flutter', ['--state-management', 'signals']),
    ('go_router', ['--routing', 'go_router']),
    ('go_router_builder', ['--routing', 'go-router-typed']),
    ('auto_route', ['--routing', 'auto_route']),
    ('auto_route_generator', ['--routing', 'auto_route']),
    ('build_runner', ['--routing', 'auto_route']),
    ('flex_color_scheme', ['--flex-color-scheme']),
    ('google_fonts', ['--google-fonts']),
    ('shared_preferences', ['--local-storage']),
    ('flutter_secure_storage', ['--secure-storage']),
    ('drift', ['--drift']),
    ('drift_flutter', ['--drift']),
    ('drift_dev', ['--drift']),
    ('flutter_dotenv', ['--dotenv']),
  ];
  final parser = buildArgParser();
  final nonInteractive = _makePromptIO([], isInteractive: false);
  for (final (pkg, flags) in collisionCases) {
    await suite.checkThrows<CliUsageException>(
      'self-collision ($pkg)',
      () => promptUserPreferences(
        parser.parse([pkg, '-y', ...flags]),
        io: nonInteractive,
      ),
      predicate: (e) => e.message.contains(pkg),
      failureMessage: 'Expected CliUsageException mentioning "$pkg"',
    );
  }

  // --- Weird --org inputs ---
  const badOrgs = <String>[
    'a..b',
    '.com.a',
    'com.a.',
    'com.1a',
    'com.a-b',
    'com.my app',
    '',
    'single',
    'Com.Example',
  ];
  for (final org in badOrgs) {
    suite.check(
      'org rejected ($org)',
      validateOrg(org) != null,
      'Expected org "$org" to be rejected',
    );
  }
  suite.check(
    'org accepted (a.b.c.d.e)',
    validateOrg('a.b.c.d.e') == null,
    'Expected org "a.b.c.d.e" to be accepted',
  );

  // --- Weird --platforms inputs ---
  final dedupPlat = validatePlatforms('ANDROID, ios, android');
  suite.check(
    'platforms dedup + normalize',
    dedupPlat.error == null &&
        _listEquals(dedupPlat.platforms ?? const [], const ['android', 'ios']),
    'Unexpected result: $dedupPlat',
  );
  for (final raw in const [
    'android,,ios',
    ',web',
    'web,',
    'fuchsia',
    '',
    '   ',
  ]) {
    suite.check(
      'platforms rejected ("$raw")',
      validatePlatforms(raw).error != null,
      'Expected platforms "$raw" to be rejected',
    );
  }

  // --- Hostile pubspec.yaml inputs ---
  final crlfPubspec = addEnvAssetToPubspec(
    'name: app\r\nflutter:\r\n  uses-material-design: true\r\n',
  );
  suite.check(
    'pubspec CRLF preserved + idempotent',
    crlfPubspec.contains('  assets:\r\n    - .env\r\n') &&
        !crlfPubspec.replaceAll('\r\n', '').contains('\n') &&
        addEnvAssetToPubspec(crlfPubspec) == crlfPubspec,
    'CRLF pubspec patch failed: ${jsonEncode(crlfPubspec)}',
  );

  final tabPubspec = addEnvAssetToPubspec(
    'flutter:\n\tassets:\n\t\t- assets/a.png\n',
  );
  suite.check(
    'pubspec tabs preserved + idempotent',
    tabPubspec == 'flutter:\n\tassets:\n\t\t- .env\n\t\t- assets/a.png\n' &&
        addEnvAssetToPubspec(tabPubspec) == tabPubspec,
    'Tab pubspec patch failed: ${jsonEncode(tabPubspec)}',
  );

  final flowPubspec = addEnvAssetToPubspec(
    'flutter:\n  uses-material-design: true\n  assets: []\n',
  );
  suite.check(
    'pubspec flow assets: [] expanded',
    flowPubspec.contains('  assets:\n    - .env\n') &&
        !flowPubspec.contains('[]') &&
        addEnvAssetToPubspec(flowPubspec) == flowPubspec,
    'Flow pubspec patch failed: ${jsonEncode(flowPubspec)}',
  );

  final inlineCommentPubspec = addEnvAssetToPubspec(
    'flutter: # app config\n  uses-material-design: true\n',
  );
  suite.check(
    'pubspec inline comment on flutter:',
    inlineCommentPubspec.contains('  assets:\n    - .env\n') &&
        addEnvAssetToPubspec(inlineCommentPubspec) == inlineCommentPubspec,
    'Inline comment pubspec patch failed: ${jsonEncode(inlineCommentPubspec)}',
  );

  for (final existing in const ['./.env', '".env"', "'.env'"]) {
    final input = 'flutter:\n  assets:\n    - $existing\n';
    suite.check(
      'pubspec already has $existing',
      addEnvAssetToPubspec(input) == input,
      'Expected idempotent no-op for $existing',
    );
  }

  final nextSectionPubspec = addEnvAssetToPubspec(
    'name: app\n\nflutter:\n  generate: true\n\ndependency_overrides:\n  foo: ^1.0.0\n',
  );
  suite.check(
    'pubspec keeps .env before next top-level section',
    nextSectionPubspec ==
        'name: app\n\nflutter:\n  generate: true\n  assets:\n    - .env\n\ndependency_overrides:\n  foo: ^1.0.0\n',
    'Section-bounded pubspec patch failed: ${jsonEncode(nextSectionPubspec)}',
  );

  final noNewlinePubspec = addEnvAssetToPubspec(
    'flutter:\n  uses-material-design: true',
  );
  suite.check(
    'pubspec preserves absence of trailing newline',
    !noNewlinePubspec.endsWith('\n') &&
        noNewlinePubspec.contains('    - .env') &&
        addEnvAssetToPubspec(noNewlinePubspec) == noNewlinePubspec,
    'No-trailing-newline pubspec failed: ${jsonEncode(noNewlinePubspec)}',
  );

  final missingFlutterPubspec = addEnvAssetToPubspec('name: app\n');
  suite.check(
    'pubspec missing flutter: section',
    missingFlutterPubspec == 'name: app\n\nflutter:\n  assets:\n    - .env\n' &&
        addEnvAssetToPubspec(missingFlutterPubspec) == missingFlutterPubspec,
    'Missing flutter section failed: ${jsonEncode(missingFlutterPubspec)}',
  );

  // --- Hostile .gitignore inputs ---
  final commentGit = addEnvToGitignore('# .env\n');
  suite.check(
    'gitignore ignores commented # .env',
    commentGit.contains('\n.env\n') && commentGit.contains('\n*.env\n'),
    'Failed on # .env: ${jsonEncode(commentGit)}',
  );

  final localGit = addEnvToGitignore('.env.local\n');
  suite.check(
    'gitignore ignores partial .env.local',
    localGit.contains('\n.env\n') && localGit.contains('\n*.env\n'),
    'Failed on .env.local: ${jsonEncode(localGit)}',
  );

  final negatedGit = addEnvToGitignore('.env\n*.env\n!.env\n');
  suite.check(
    'gitignore re-adds .env after !.env negation',
    negatedGit.endsWith('\n.env\n') &&
        addEnvToGitignore(negatedGit) == negatedGit,
    'Failed on negation: ${jsonEncode(negatedGit)}',
  );

  for (final covered in const ['/.env', '**/.env', '.env*']) {
    final input = '$covered\n*.env\n';
    suite.check(
      'gitignore recognizes $covered',
      addEnvToGitignore(input) == input,
      'Expected no-op for $covered',
    );
  }

  final crlfGit = addEnvToGitignore('build/\r\n.dart_tool/\r\n');
  suite.check(
    'gitignore CRLF preserved + idempotent',
    crlfGit.contains('\r\n.env\r\n*.env\r\n') &&
        !crlfGit.replaceAll('\r\n', '').contains('\n') &&
        addEnvToGitignore(crlfGit) == crlfGit,
    'Failed on CRLF gitignore: ${jsonEncode(crlfGit)}',
  );

  final emptyGit = addEnvToGitignore('');
  suite.check(
    'gitignore empty file',
    emptyGit.contains('.env\n*.env\n') &&
        addEnvToGitignore(emptyGit) == emptyGit,
    'Failed on empty gitignore: ${jsonEncode(emptyGit)}',
  );

  final doubleNewlineGit = addEnvToGitignore('build/\n\n');
  suite.check(
    'gitignore trailing blank line avoids triple newline',
    !doubleNewlineGit.contains('\n\n\n') &&
        doubleNewlineGit.contains('.env\n*.env\n'),
    'Failed on trailing \\n\\n: ${jsonEncode(doubleNewlineGit)}',
  );

  // --- Weird filesystem paths ---
  final tempDir = await Directory.systemTemp.createTemp('cfa_eval_paths_');
  try {
    final okRunner = _FakeProcessRunner((exe, args, cwd) async {
      if (exe == 'flutter' && args.first == 'create') {
        await _simulateFlutterCreate(args.last);
      }
      return ProcessResult(1, 0, 'ok', '');
    });

    final weirdDirNames = <String>[
      'dir with spaces',
      r'dir $HOME var',
      'dir `backtick`',
      if (!Platform.isWindows) 'dir "quotes"',
    ];

    for (final dirName in weirdDirNames) {
      final parent = Directory('${tempDir.path}/$dirName');
      await parent.create(recursive: true);
      final outBuf = StringBuffer();
      final config = Config(
        projectName: 'path_app',
        outputDirectory: parent.path,
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      );
      try {
        await scaffoldProject(
          config,
          processRunner: okRunner,
          logger: Logger(
            out: outBuf,
            err: StringBuffer(),
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );
        final outText = outBuf.toString();
        final escapedOk =
            dirName.contains(r'$HOME')
                ? outText.contains(r'\$HOME')
                : dirName.contains('`')
                ? outText.contains(r'\`backtick\`')
                : dirName.contains('"')
                ? outText.contains(r'\"quotes\"')
                : outText.contains('cd "${config.projectPath}"');
        suite.check(
          'weird path ($dirName)',
          File('${config.projectPath}/lib/main.dart').existsSync() && escapedOk,
          'Path succeeded but shell escaping or file output failed:\n$outText',
        );
      } on Object catch (e) {
        suite.fail('weird path ($dirName)', 'Unexpected error: $e');
      }
    }

    // Symlinked --output directory succeeds.
    final realOut = Directory('${tempDir.path}/real_out');
    await realOut.create();
    final linkOut = Link('${tempDir.path}/link_out');
    await linkOut.create(realOut.path);
    final symConfig = Config(
      projectName: 'sym_app',
      outputDirectory: linkOut.path,
      stateManagement: StateManagementOption.none,
      routing: RoutingOption.none,
      useFlexColorScheme: false,
      createLocalStorageService: false,
      initializeSizeUtils: false,
      initializeDotEnv: false,
    );
    try {
      await scaffoldProject(
        symConfig,
        processRunner: okRunner,
        logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
        handleSignals: false,
      );
      suite.check(
        'symlinked --output dir succeeds',
        File('${realOut.path}/sym_app/lib/main.dart').existsSync(),
        'Expected project inside symlink target',
      );
    } on Object catch (e) {
      suite.fail('symlinked --output dir succeeds', 'Unexpected error: $e');
    }

    // Dangling symlink target rejected safely without deleting link.
    final danglingPath = '${tempDir.path}/dangling_target';
    await Link(danglingPath).create('${tempDir.path}/missing_dest');
    final neverRunner = _FakeProcessRunner(
      (_, __, ___) async => throw StateError('Should not invoke process'),
    );
    await suite.checkThrows<ScaffoldException>(
      'dangling symlink target rejected',
      () => scaffoldProject(
        symConfig.copyWith(
          projectName: 'dangling_target',
          outputDirectory: tempDir.path,
        ),
        processRunner: neverRunner,
        logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
        handleSignals: false,
      ),
    );
    suite.check(
      'dangling symlink preserved',
      FileSystemEntity.typeSync(danglingPath, followLinks: false) ==
          FileSystemEntityType.link,
      'Dangling symlink was removed or altered',
    );

    // File as --output rejected safely without deleting file.
    final outputFile = File('${tempDir.path}/regular_output_file');
    await outputFile.writeAsString('preserve-me');
    await suite.checkThrows<ScaffoldException>(
      'file as --output rejected',
      () => scaffoldProject(
        symConfig.copyWith(
          projectName: 'child_app',
          outputDirectory: outputFile.path,
        ),
        processRunner: neverRunner,
        logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
        handleSignals: false,
      ),
    );
    suite.check(
      'file as --output preserved',
      outputFile.existsSync() && outputFile.readAsStringSync() == 'preserve-me',
      'Output file was deleted or modified',
    );
  } finally {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  }

  return suite;
}

// ---------------------------------------------------------------------------
// Suite 4: CLI Contract & Interactive Prompt Resilience
// ---------------------------------------------------------------------------
Future<_SuiteResult> _evalCliContractAndPrompts() async {
  final suite = _SuiteResult('CLI Contract & Interactive Resilience');
  final parser = buildArgParser();

  // Non-interactive missing flags -> CliUsageException (64).
  await suite.checkThrows<CliUsageException>(
    'non-interactive missing flags -> exit 64',
    () => promptUserPreferences(
      parser.parse(['my_app']),
      io: _makePromptIO([], isInteractive: false),
    ),
    predicate: (e) => e.exitCode == 64,
  );

  // Interactive EOF mid-wizard -> UserCancelledException (130).
  await suite.checkThrows<UserCancelledException>(
    'interactive EOF mid-wizard -> exit 130',
    () => promptUserPreferences(
      parser.parse([]),
      io: _makePromptIO(['valid_app', 'riverpod', null], isInteractive: true),
      logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
    ),
    predicate: (e) => e.exitCode == 130,
  );

  // Interactive retries on invalid inputs, out-of-range menu numbers, and aliases.
  final retryErr = StringBuffer();
  final retryIo = _makePromptIO(
    [
      'Bad Name', // invalid
      '123', // invalid
      'class', // invalid keyword
      'retry_app', // valid
      '0', // out-of-range low
      '-1', // negative
      '99', // out-of-range high
      'RIVERPOD-GEN', // case-insensitive alias
      '9', // out-of-range
      'go-router-typed', // alias
      'maybe', // invalid bool
      'nope', // invalid bool
      'y', // flex
      'n', // fonts
      'n', // local
      'n', // secure
      'n', // drift
      'y', // size
      '', // dotenv default false
    ],
    err: retryErr,
    isInteractive: true,
  );
  try {
    final cfg = await promptUserPreferences(
      parser.parse([]),
      io: retryIo,
      logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
    );
    suite.check(
      'interactive retry + out-of-range + aliases',
      cfg.projectName == 'retry_app' &&
          cfg.stateManagement == StateManagementOption.riverpodGen &&
          cfg.routing == RoutingOption.goRouterTyped &&
          cfg.useFlexColorScheme &&
          cfg.initializeSizeUtils &&
          !cfg.initializeDotEnv,
      'Unexpected resolved config:\n$cfg',
    );
  } on Object catch (e) {
    suite.fail(
      'interactive retry + out-of-range + aliases',
      'Unexpected error: $e',
    );
  }

  // Case-insensitive RoutingOption / StateManagementOption aliases.
  for (final (raw, expected) in const [
    ('go-router-typed', RoutingOption.goRouterTyped),
    ('GO_ROUTER', RoutingOption.goRouter),
    ('AUTO-ROUTE', RoutingOption.autoRoute),
  ]) {
    suite.check(
      'routing alias ($raw)',
      RoutingOption.parse(raw) == expected,
      'Failed to parse $raw as $expected',
    );
  }
  suite.check(
    'state alias (RIVERPOD-GEN)',
    StateManagementOption.parse('RIVERPOD-GEN') ==
        StateManagementOption.riverpodGen,
    'Failed to parse RIVERPOD-GEN',
  );

  // Interactive dependency-collision recovery.
  final collisionErr = StringBuffer();
  final collisionIo = _makePromptIO(
    [
      'provider', // collides with provider dep
      'provider', // state mgmt
      'go-router', // routing
      'n', // flex
      'n', // fonts
      'n', // local
      'n', // secure
      'n', // drift
      'n', // size
      'n', // dotenv
      'provider', // collides again on retry
      'safe_app', // resolves cleanly
    ],
    err: collisionErr,
    isInteractive: true,
  );
  try {
    final cfg = await promptUserPreferences(
      parser.parse([]),
      io: collisionIo,
      logger: Logger(
        out: StringBuffer(),
        err: collisionErr,
        useColorOut: false,
        useColorErr: false,
      ),
    );
    suite.check(
      'interactive dependency-collision recovery',
      cfg.projectName == 'safe_app' &&
          collisionErr.toString().contains(
            'conflicts with selected dependency',
          ),
      'Recovery failed: projectName=${cfg.projectName}, err=$collisionErr',
    );
  } on Object catch (e) {
    suite.fail(
      'interactive dependency-collision recovery',
      'Unexpected error: $e',
    );
  }

  // NO_COLOR via CLI subprocess.
  final noColorEnvRes = await Process.run(
    Platform.resolvedExecutable,
    ['bin/create_flutter_app.dart', 'my_app', '-y', '--org', 'bad'],
    environment: {'NO_COLOR': '1'},
  );
  suite.check(
    'NO_COLOR disables ANSI on stderr (exit 64)',
    noColorEnvRes.exitCode == 64 &&
        !noColorEnvRes.stderr.toString().contains('\x1B['),
    'exit=${noColorEnvRes.exitCode}, stderr=${jsonEncode(noColorEnvRes.stderr)}',
  );

  // --no-color via CLI subprocess and Logger.
  final noColorFlagRes = await Process.run(Platform.resolvedExecutable, [
    'bin/create_flutter_app.dart',
    'my_app',
    '-y',
    '--no-color',
    '--org',
    'bad',
  ]);
  suite.check(
    '--no-color disables ANSI on stderr (exit 64)',
    noColorFlagRes.exitCode == 64 &&
        !noColorFlagRes.stderr.toString().contains('\x1B['),
    'exit=${noColorFlagRes.exitCode}, stderr=${jsonEncode(noColorFlagRes.stderr)}',
  );

  final loggerOut = StringBuffer();
  final loggerErr = StringBuffer();
  final colorOverrideLogger = Logger(
    out: loggerOut,
    err: loggerErr,
    noColor: true,
    useColorOut: true,
    useColorErr: true,
  );
  colorOverrideLogger.info('plain');
  colorOverrideLogger.error('err');
  suite.check(
    'Logger noColor overrides stream color flags',
    !loggerOut.toString().contains('\x1B[') &&
        !loggerErr.toString().contains('\x1B['),
    'ANSI escape leaked with noColor=true',
  );

  // --quiet stream isolation.
  final qOut = StringBuffer();
  final qErr = StringBuffer();
  final quietLogger = Logger(
    out: qOut,
    err: qErr,
    verbose: true,
    quiet: true,
    noColor: true,
  );
  quietLogger.info('hidden');
  quietLogger.success('hidden');
  quietLogger.plain('hidden');
  quietLogger.debug('hidden');
  quietLogger.warning('warn');
  quietLogger.error('err');
  suite.check(
    '--quiet stream isolation',
    qOut.toString().isEmpty &&
        qErr.toString().contains('warn') &&
        qErr.toString().contains('err') &&
        !qErr.toString().contains('hidden'),
    'out=${jsonEncode(qOut.toString())}, err=${jsonEncode(qErr.toString())}',
  );

  return suite;
}

// ---------------------------------------------------------------------------
// Suite 5: Scaffolder Failure & Rollback Integrity
// ---------------------------------------------------------------------------
Future<_SuiteResult> _evalRollbackIntegrity() async {
  final suite = _SuiteResult('Scaffolder Failure & Rollback Integrity');
  final tempDir = await Directory.systemTemp.createTemp('cfa_eval_rollback_');
  try {
    final stages = <(String, String)>[
      ('create_partial', 'create'),
      ('create_nodir', 'create'),
      ('pub_add_runtime', 'pub_runtime'),
      ('pub_add_dev', 'pub_dev'),
      ('build_runner', 'build_runner'),
      ('format', 'format'),
    ];

    for (final (name, failStage) in stages) {
      final runner = _FakeProcessRunner((exe, args, cwd) async {
        if (exe == 'flutter' && args.first == 'create') {
          if (failStage == 'create' && name == 'create_partial') {
            await Directory(args.last).create(recursive: true);
            return ProcessResult(1, 1, '', 'create crashed');
          }
          if (failStage == 'create' && name == 'create_nodir') {
            return ProcessResult(1, 1, '', 'sdk missing');
          }
          await _simulateFlutterCreate(args.last);
          return ProcessResult(1, 0, 'created', '');
        }
        if (exe == 'flutter' && args.first == 'pub' && args[1] == 'add') {
          final isDev = args.length >= 3 && args[2] == '--dev';
          if (failStage == 'pub_runtime' && !isDev) {
            return ProcessResult(1, 1, 'runtime pub failure', '');
          }
          if (failStage == 'pub_dev' && isDev) {
            return ProcessResult(1, 1, '', 'dev pub failure');
          }
        }
        if (exe == 'dart' &&
            args.length >= 2 &&
            args[0] == 'run' &&
            args[1] == 'build_runner' &&
            failStage == 'build_runner') {
          return ProcessResult(1, 1, '', 'build_runner failure');
        }
        if (exe == 'dart' && args.first == 'format' && failStage == 'format') {
          return ProcessResult(1, 1, '', 'format failure');
        }
        return ProcessResult(1, 0, 'ok', '');
      });

      final config = Config(
        projectName: 'rb_$name',
        outputDirectory: tempDir.path,
        stateManagement: StateManagementOption.provider,
        routing: RoutingOption.autoRoute,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: true,
      );

      await suite.checkThrows<ScaffoldException>(
        'rollback throws ScaffoldException ($name)',
        () => scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
          handleSignals: false,
        ),
      );
      suite.check(
        'rollback deletes partial dir ($name)',
        !Directory(config.projectPath).existsSync(),
        'Partial directory remained at ${config.projectPath}',
      );
    }

    // Zero data loss on pre-existing directory and regular file.
    final preExistingDir = Directory('${tempDir.path}/keep_dir');
    await preExistingDir.create();
    final sentinel = File('${preExistingDir.path}/important.txt');
    await sentinel.writeAsString('do-not-lose');

    final preExistingFile = File('${tempDir.path}/keep_file');
    await preExistingFile.writeAsString('precious');

    final neverRunner = _FakeProcessRunner(
      (_, __, ___) async => throw StateError('Should not run'),
    );

    final baseConfig = Config(
      projectName: 'keep_dir',
      outputDirectory: tempDir.path,
      stateManagement: StateManagementOption.none,
      routing: RoutingOption.none,
      useFlexColorScheme: false,
      createLocalStorageService: false,
      initializeSizeUtils: false,
      initializeDotEnv: false,
    );

    await suite.checkThrows<ScaffoldException>(
      'pre-existing dir rejected',
      () => scaffoldProject(
        baseConfig,
        processRunner: neverRunner,
        logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
        handleSignals: false,
      ),
    );
    suite.check(
      'pre-existing dir sentinel intact',
      sentinel.existsSync() && sentinel.readAsStringSync() == 'do-not-lose',
      'Pre-existing directory data was lost!',
    );

    await suite.checkThrows<ScaffoldException>(
      'pre-existing file rejected',
      () => scaffoldProject(
        baseConfig.copyWith(projectName: 'keep_file'),
        processRunner: neverRunner,
        logger: Logger(out: StringBuffer(), err: StringBuffer(), quiet: true),
        handleSignals: false,
      ),
    );
    suite.check(
      'pre-existing file intact',
      preExistingFile.existsSync() &&
          preExistingFile.readAsStringSync() == 'precious',
      'Pre-existing file data was lost!',
    );
  } finally {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  }
  return suite;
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
      help: 'Emit pure JSON evaluation report to stdout.',
    );
}

void _printScorecard(List<_SuiteResult> suites) {
  final header =
      '${'Suite'.padRight(42)} ${'Pass'.padLeft(7)} '
      '${'Fail'.padLeft(6)} ${'Total'.padLeft(7)}  Status';
  stdout.writeln('create_flutter_app Evaluation Scorecard');
  stdout.writeln('');
  stdout.writeln(header);
  stdout.writeln('-' * header.length);

  var totalPassed = 0;
  var totalFailed = 0;
  for (final s in suites) {
    totalPassed += s.passed;
    totalFailed += s.failed;
    final status = s.failed == 0 ? 'PASS' : 'FAIL';
    stdout.writeln(
      '${s.name.padRight(42)} '
      '${'${s.passed}'.padLeft(7)} '
      '${'${s.failed}'.padLeft(6)} '
      '${'${s.total}'.padLeft(7)}  $status',
    );
  }

  stdout.writeln('-' * header.length);
  final overallStatus = totalFailed == 0 ? 'PASS' : 'FAIL';
  stdout.writeln(
    '${'TOTAL'.padRight(42)} '
    '${'$totalPassed'.padLeft(7)} '
    '${'$totalFailed'.padLeft(6)} '
    '${'${totalPassed + totalFailed}'.padLeft(7)}  $overallStatus',
  );

  if (totalFailed > 0) {
    stdout.writeln('');
    stdout.writeln('Failures:');
    for (final s in suites) {
      for (final f in s.failures) {
        stdout.writeln('  [${s.name}] ${f.check}: ${f.message}');
      }
    }
  }
}

Future<void> main(List<String> arguments) async {
  final parser = _buildParser();
  late final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}');
    stderr.writeln('Usage: dart run tool/eval.dart [--json] [--help]');
    exit(64);
  }

  if (args['help'] as bool) {
    stdout.writeln('tool/eval.dart — create_flutter_app evaluation harness\n');
    stdout.writeln('Usage: dart run tool/eval.dart [options]\n');
    stdout.writeln('Options:');
    stdout.writeln(parser.usage);
    exit(0);
  }

  final jsonMode = args['json'] as bool;
  final combos = _all3072Configs();

  final suites = <_SuiteResult>[
    _evalMatrixInvariants(combos),
    await _evalDartSyntaxValidity(combos),
    await _evalAdversarialEdgeCases(),
    await _evalCliContractAndPrompts(),
    await _evalRollbackIntegrity(),
  ];

  final totalPassed = suites.fold<int>(0, (acc, s) => acc + s.passed);
  final totalFailed = suites.fold<int>(0, (acc, s) => acc + s.failed);

  if (jsonMode) {
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'dartVersion': Platform.version,
        'passed': totalPassed,
        'failed': totalFailed,
        'total': totalPassed + totalFailed,
        'allPassed': totalFailed == 0,
        'suites': [for (final s in suites) s.toJson()],
      }),
    );
  } else {
    _printScorecard(suites);
  }

  exit(totalFailed == 0 ? 0 : 1);
}
