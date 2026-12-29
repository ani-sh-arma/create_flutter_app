import 'dart:async';
import 'dart:io';

import 'package:create_flutter_app/config.dart';
import 'package:create_flutter_app/logger.dart';
import 'package:create_flutter_app/src/cli_theme.dart';
import 'package:create_flutter_app/src/exceptions.dart';
import 'package:create_flutter_app/src/file_patchers.dart';
import 'package:create_flutter_app/src/process_runner.dart';
import 'package:create_flutter_app/src/scaffold_plan.dart';
import 'package:create_flutter_app/src/spinner.dart';

const _defaultCommandTimeout = Duration(minutes: 5);
const _defaultBuildRunnerTimeout = Duration(minutes: 10);
const _defaultFormatTimeout = Duration(minutes: 2);
final _safePathCharsRegex = RegExp(r'^[a-zA-Z0-9_./\\:-]+$');

/// Scaffolds a new Flutter project based on the provided [config].
///
/// When [Config.dryRun] is `true`, prints a preview built from
/// [buildScaffoldPlan] without modifying the file system or invoking any
/// external commands.
///
/// Orchestrates:
/// 1. `flutter create` with `--project-name`, optional `--org`, `--platforms`,
///    `--description`, `--no-pub` (when extra dependencies will be added), and
///    target path.
/// 2. Patching `pubspec.yaml` / `.gitignore` and writing `.env` / `.env.example`
///    before `flutter pub add` when `.env` is enabled.
/// 3. A single combined `flutter pub add` for runtime and dev dependencies
///    (prefixing dev dependencies with `dev:`).
/// 4. Writing generated files and `.gitkeep` placeholders for empty directories.
/// 5. `dart run build_runner build --delete-conflicting-outputs` (for codegen).
/// 6. `dart format lib test`
///
/// Throws [ScaffoldException] on validation, filesystem, or command failures
/// and rolls back any newly created project directory.
Future<void> scaffoldProject(
  Config config, {
  ProcessRunner? processRunner,
  Logger? logger,
  bool handleSignals = true,
  Duration? commandTimeout,
}) async {
  final log = logger ?? defaultLogger;
  final runner = processRunner ?? const SystemProcessRunner();
  final plan = buildScaffoldPlan(config);

  if (config.dryRun) {
    _printDryRunSummary(config, plan, log);
    return;
  }

  final projectPath = config.projectPath;
  final projectDir = Directory(projectPath);
  final totalStopwatch = Stopwatch()..start();

  final hasDeps =
      plan.runtimeDependencies.isNotEmpty || plan.devDependencies.isNotEmpty;
  final totalSteps = 3 + (hasDeps ? 1 : 0) + (plan.runsBuildRunner ? 1 : 0);
  var step = 0;

  var createdProjectDir = false;
  var cleaningUp = false;
  final signalSubscriptions = <StreamSubscription<ProcessSignal>>[];
  Spinner? activeSpinner;

  Future<void> cleanupPartialProject({required bool onSignal}) async {
    if (!createdProjectDir || cleaningUp) return;
    cleaningUp = true;
    try {
      if (await projectDir.exists()) {
        await projectDir.delete(recursive: true);
        if (onSignal) {
          log.success('Cleaned up partial project directory.');
        } else {
          log.warning('Cleaned up partial project directory at $projectPath.');
        }
      }
    } on FileSystemException catch (e) {
      final message =
          onSignal
              ? 'Failed to clean up "$projectPath": ${e.message}'
              : 'Failed to clean up partial project directory "$projectPath": '
                  '${e.message}';
      log.warning(message);
    }
  }

  if (handleSignals) {
    var cancelling = false;
    Future<void> onSignal(ProcessSignal signal) async {
      if (cancelling) return;
      cancelling = true;
      activeSpinner?.stop();
      log.warning('Scaffolding cancelled. Cleaning up...');
      if (runner is SystemProcessRunner) {
        await SystemProcessRunner.cancelActive();
      }
      await cleanupPartialProject(onSignal: true);
      for (final sub in signalSubscriptions) {
        await sub.cancel();
      }
      exit(signal == ProcessSignal.sigterm ? 143 : 130);
    }

    signalSubscriptions.add(ProcessSignal.sigint.watch().listen(onSignal));
    if (!Platform.isWindows) {
      signalSubscriptions.add(ProcessSignal.sigterm.watch().listen(onSignal));
    }
  }

  try {
    if (FileSystemEntity.typeSync(projectPath, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw ScaffoldException(
        "A file or directory already exists at '$projectPath'. "
        'Please remove it or choose a different project name or output directory.',
      );
    }

    final outputDir = config.outputDirectory;
    if (outputDir != null && outputDir.isNotEmpty) {
      final resolvedOutputType = FileSystemEntity.typeSync(outputDir);
      final rawOutputType = FileSystemEntity.typeSync(
        outputDir,
        followLinks: false,
      );
      if (resolvedOutputType != FileSystemEntityType.directory &&
          (resolvedOutputType != FileSystemEntityType.notFound ||
              rawOutputType != FileSystemEntityType.notFound)) {
        throw ScaffoldException(
          "Output path '$outputDir' exists and is not a directory.",
        );
      }
      await Directory(outputDir).create(recursive: true);
    }

    final defaultTimeout = commandTimeout ?? _defaultCommandTimeout;
    final buildRunnerTimeout = commandTimeout ?? _defaultBuildRunnerTimeout;
    final formatTimeout = commandTimeout ?? _defaultFormatTimeout;

    final theme = CliTheme(useColor: log.useColorOut);
    log.plain(
      theme.renderBox(
        title: 'Project Configuration',
        lines: theme.renderKeyValueRows(_buildConfigRows(config, theme)),
      ),
    );
    log.plain('');

    step++;
    final createSpinner = Spinner(
      '[$step/$totalSteps] Creating project at $projectPath...',
      logger: log,
    )..start();
    activeSpinner = createSpinner;
    createdProjectDir = true;
    await _createProject(
      config,
      runner,
      log,
      hasDeps: hasDeps,
      timeout: defaultTimeout,
    );
    createSpinner.succeed('[$step/$totalSteps] Created Flutter project');
    activeSpinner = null;

    // Patch pubspec.yaml and write .env/.env.example BEFORE `flutter pub add`
    // so dependency resolution runs once against the final pubspec.yaml.
    if (config.initializeDotEnv) {
      await _setupDotEnvFiles(projectDir, plan, log);
    }

    if (hasDeps) {
      step++;
      final depsSpinner = Spinner(
        '[$step/$totalSteps] Adding dependencies...',
        logger: log,
      )..start();
      activeSpinner = depsSpinner;
      await _addDependencies(
        projectDir,
        plan,
        runner,
        log,
        timeout: defaultTimeout,
      );
      depsSpinner.succeed('[$step/$totalSteps] Added dependencies');
      activeSpinner = null;
    }

    step++;
    final filesSpinner = Spinner(
      '[$step/$totalSteps] Generating project files...',
      logger: log,
    )..start();
    activeSpinner = filesSpinner;
    await _writeProjectFiles(config, projectDir, plan, log);
    filesSpinner.succeed('[$step/$totalSteps] Generated project files');
    activeSpinner = null;

    if (plan.runsBuildRunner) {
      step++;
      final buildRunnerSpinner = Spinner(
        '[$step/$totalSteps] Running build_runner...',
        logger: log,
      )..start();
      activeSpinner = buildRunnerSpinner;
      await _runOrThrow(
        runner,
        'dart',
        ['run', 'build_runner', 'build', '--delete-conflicting-outputs'],
        workingDirectory: projectDir.path,
        errorTitle: 'Running build_runner failed',
        logger: log,
        timeout: buildRunnerTimeout,
      );
      buildRunnerSpinner.succeed('[$step/$totalSteps] Ran build_runner');
      activeSpinner = null;
    }

    step++;
    final formatSpinner = Spinner(
      '[$step/$totalSteps] Formatting project...',
      logger: log,
    )..start();
    activeSpinner = formatSpinner;
    await _runOrThrow(
      runner,
      'dart',
      ['format', 'lib', 'test'],
      workingDirectory: projectDir.path,
      errorTitle: 'Formatting project failed',
      logger: log,
      timeout: formatTimeout,
    );
    formatSpinner.succeed('[$step/$totalSteps] Formatted project');
    activeSpinner = null;

    totalStopwatch.stop();
    log.success(
      'Project created successfully at $projectPath in '
      '${formatElapsed(totalStopwatch.elapsed)}!',
    );
    _printNextSteps(config, plan, log);
  } catch (e) {
    activeSpinner?.fail();
    activeSpinner = null;
    await cleanupPartialProject(onSignal: false);

    if (e is ScaffoldException) rethrow;
    if (e is FileSystemException) {
      throw ScaffoldException(
        'File system error while scaffolding project.',
        details: e.message,
      );
    }
    rethrow;
  } finally {
    activeSpinner?.stop();
    for (final sub in signalSubscriptions) {
      await sub.cancel();
    }
  }
}

List<(String, String)> _buildConfigRows(Config config, CliTheme theme) {
  String flag(bool enabled) =>
      enabled ? theme.badgeEnabled('Enabled') : theme.badgeDisabled('Off');

  return <(String, String)>[
    ('Project name', theme.bold(config.projectName)),
    ('Target path', config.projectPath),
    if (config.org != null && config.org!.isNotEmpty)
      ('Organization', config.org!),
    if (config.platforms != null && config.platforms!.isNotEmpty)
      ('Platforms', config.platforms!.join(', ')),
    if (config.description != null && config.description!.isNotEmpty)
      ('Description', config.description!),
    ('State mgmt', theme.accent(config.stateManagement.name)),
    ('Routing', theme.accent(config.routing.name)),
    ('FlexColorScheme', flag(config.useFlexColorScheme)),
    ('GoogleFonts', flag(config.useGoogleFonts)),
    ('LocalStorage', flag(config.createLocalStorageService)),
    ('SecureStorage', flag(config.createSecureStorageService)),
    ('Drift', flag(config.useDrift)),
    ('SizeUtils', flag(config.initializeSizeUtils)),
    ('DotEnv', flag(config.initializeDotEnv)),
  ];
}

void _printDryRunSummary(Config config, ScaffoldPlan plan, Logger log) {
  final theme = CliTheme(useColor: log.useColorOut);

  log.plain(theme.warning('=== DRY RUN — nothing will be created ==='));
  log.plain('');
  log.plain(
    theme.renderBox(
      title: 'Configuration',
      lines: theme.renderKeyValueRows(_buildConfigRows(config, theme)),
    ),
  );

  if (plan.runtimeDependencies.isNotEmpty || plan.devDependencies.isNotEmpty) {
    log.plain('');
    log.plain(theme.accent('Dependencies'));
    if (plan.runtimeDependencies.isNotEmpty) {
      log.plain(
        '  Runtime dependencies: ${plan.runtimeDependencies.join(', ')}',
      );
    }
    if (plan.devDependencies.isNotEmpty) {
      log.plain('  Dev dependencies    : ${plan.devDependencies.join(', ')}');
    }
  }

  if (plan.runsBuildRunner) {
    log.plain('');
    log.plain(theme.accent('Code generation'));
    log.plain('  dart run build_runner build --delete-conflicting-outputs');
  }

  final sep = Platform.pathSeparator;
  log.plain('');
  log.plain(theme.accent('Directories'));
  for (final dir in plan.standardDirectories) {
    final suffix =
        plan.emptyDirectoriesForGitkeep.contains(dir)
            ? theme.dim(' (.gitkeep)')
            : '';
    log.plain('  ${_joinPath(config.projectPath, dir)}$sep$suffix');
  }

  log.plain('');
  log.plain(theme.accent('Files to generate'));
  for (final path in plan.filesToWrite.keys) {
    log.plain('  ${_joinPath(config.projectPath, path)}');
  }

  if (plan.filesToModify.isNotEmpty) {
    log.plain('');
    log.plain(theme.accent('Files to modify'));
    for (final path in plan.filesToModify) {
      log.plain('  ${_joinPath(config.projectPath, path)}');
    }
  }

  if (FileSystemEntity.typeSync(config.projectPath, followLinks: false) !=
      FileSystemEntityType.notFound) {
    log.warning(
      "Target path '${config.projectPath}' already exists. "
      'A real run will fail unless it is removed or another name/output is chosen.',
    );
  }
}

Future<void> _createProject(
  Config config,
  ProcessRunner runner,
  Logger log, {
  required bool hasDeps,
  required Duration timeout,
}) async {
  final args = <String>[
    'create',
    '--project-name',
    config.projectName,
    if (hasDeps) '--no-pub',
    if (config.org != null && config.org!.isNotEmpty) ...['--org', config.org!],
    if (config.platforms != null && config.platforms!.isNotEmpty) ...[
      '--platforms',
      config.platforms!.join(','),
    ],
    if (config.description != null && config.description!.isNotEmpty) ...[
      '--description',
      config.description!,
    ],
    config.projectPath,
  ];

  await _runOrThrow(
    runner,
    'flutter',
    args,
    errorTitle: 'Creating project failed',
    logger: log,
    timeout: timeout,
  );
}

Future<void> _setupDotEnvFiles(
  Directory projectDir,
  ScaffoldPlan plan,
  Logger log,
) async {
  final envEntries = <MapEntry<File, String>>[
    for (final relPath in const ['.env', '.env.example'])
      if (plan.filesToWrite[relPath] case final content?)
        MapEntry(File(_joinPath(projectDir.path, relPath)), content),
  ];
  if (envEntries.isNotEmpty) {
    await projectDir.create(recursive: true);
    await Future.wait([
      for (final entry in envEntries)
        entry.key.writeAsString(entry.value).then((_) {
          log.debug('Generated: ${entry.key.path}');
        }),
    ]);
  }

  final pubspecFile = File(_joinPath(projectDir.path, 'pubspec.yaml'));
  final gitignoreFile = File(_joinPath(projectDir.path, '.gitignore'));
  final existsResults = await Future.wait([
    pubspecFile.exists(),
    gitignoreFile.exists(),
  ]);
  final pubspecExists = existsResults[0];
  final gitignoreExists = existsResults[1];

  if (!pubspecExists) {
    throw ScaffoldException(
      'Expected pubspec.yaml at ${pubspecFile.path} to register .env asset.',
    );
  }

  final readResults = await Future.wait<String>([
    pubspecFile.readAsString(),
    if (gitignoreExists) gitignoreFile.readAsString(),
  ]);

  final updatedPubspec = addEnvAssetToPubspec(readResults[0]);
  final writes = <Future<void>>[
    pubspecFile.writeAsString(updatedPubspec).then((_) {
      log.debug('Patched: ${pubspecFile.path}');
    }),
  ];

  if (gitignoreExists) {
    final updatedGitignore = addEnvToGitignore(readResults[1]);
    writes.add(
      gitignoreFile.writeAsString(updatedGitignore).then((_) {
        log.debug('Patched: ${gitignoreFile.path}');
      }),
    );
  } else {
    log.warning(
      'No .gitignore found at ${gitignoreFile.path}; skipped adding .env entries.',
    );
  }

  await Future.wait(writes);
}

Future<void> _addDependencies(
  Directory projectDir,
  ScaffoldPlan plan,
  ProcessRunner runner,
  Logger log, {
  required Duration timeout,
}) async {
  final specs = <String>[
    ...plan.runtimeDependencies,
    for (final dep in plan.devDependencies) 'dev:$dep',
  ];
  if (specs.isEmpty) return;

  log.debug('Adding dependencies: ${specs.join(', ')}');
  await _runOrThrow(
    runner,
    'flutter',
    ['pub', 'add', ...specs],
    workingDirectory: projectDir.path,
    errorTitle: 'Adding dependencies failed',
    logger: log,
    timeout: timeout,
  );
}

Future<void> _writeProjectFiles(
  Config config,
  Directory projectDir,
  ScaffoldPlan plan,
  Logger log,
) async {
  final filesToCreate = <MapEntry<File, String>>[];
  final dirPaths = <String>{};

  for (final entry in plan.filesToWrite.entries) {
    if (config.initializeDotEnv &&
        (entry.key == '.env' || entry.key == '.env.example')) {
      continue;
    }
    final file = File(_joinPath(projectDir.path, entry.key));
    dirPaths.add(file.parent.path);
    filesToCreate.add(MapEntry(file, entry.value));
  }

  final gitkeepFiles = <File>[];
  for (final relDir in plan.emptyDirectoriesForGitkeep) {
    final dirPath = _joinPath(projectDir.path, relDir);
    dirPaths.add(dirPath);
    gitkeepFiles.add(File(_joinPath(dirPath, '.gitkeep')));
  }

  await Future.wait([
    for (final dirPath in dirPaths) Directory(dirPath).create(recursive: true),
  ]);

  await Future.wait([
    for (final entry in filesToCreate)
      entry.key.writeAsString(entry.value).then((_) {
        log.debug('Generated: ${entry.key.path}');
      }),
    for (final gitkeep in gitkeepFiles)
      gitkeep.exists().then((exists) async {
        if (!exists) {
          await gitkeep.create();
        }
        log.debug('Created empty directory placeholder: ${gitkeep.path}');
      }),
  ]);
}

Future<void> _runOrThrow(
  ProcessRunner runner,
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  required String errorTitle,
  required Logger logger,
  required Duration timeout,
}) async {
  logger.debug('Running: $executable ${arguments.join(' ')}');
  final result = await runner.run(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    timeout: timeout,
  );

  final stdoutText = result.stdout.toString().trim();
  if (result.exitCode == 0) {
    if (stdoutText.isNotEmpty) {
      logger.debug(stdoutText);
    }
    return;
  }

  final details = formatProcessError(result);
  throw ScaffoldException(
    errorTitle,
    details: details.isEmpty ? 'Exit code ${result.exitCode}.' : details,
  );
}

void _printNextSteps(Config config, ScaffoldPlan plan, Logger log) {
  final theme = CliTheme(useColor: log.useColorOut);
  final lines = <String>[
    '${theme.dim(r'$')} ${theme.bold('cd ${_shellQuotePath(config.projectPath)}')}',
    '${theme.dim(r'$')} ${theme.bold('flutter run')}',
    if (config.initializeDotEnv || plan.runsBuildRunner) '',
    if (config.initializeDotEnv)
      theme.warning(
        '# Review .env and keep real secrets out of client builds (bundled as plaintext assets).',
      ),
    if (plan.runsBuildRunner)
      theme.dim(
        '# After modifying annotated routes, providers, or database tables, re-run: dart run build_runner build --delete-conflicting-outputs',
      ),
  ];

  log.plain('');
  log.plain(theme.renderBox(title: 'Next steps:', lines: lines));
}

String _shellQuotePath(String path) {
  if (_safePathCharsRegex.hasMatch(path)) {
    return path;
  }
  final escaped =
      Platform.isWindows
          ? path.replaceAll('"', r'\"')
          : path
              .replaceAll(r'\', r'\\')
              .replaceAll('"', r'\"')
              .replaceAll(r'$', r'\$')
              .replaceAll('`', r'\`');
  return '"$escaped"';
}

String _joinPath(String base, String relative) {
  final sep = Platform.pathSeparator;
  final normalizedRelative = relative.replaceAll('/', sep);
  if (base.endsWith(sep) || base.endsWith('/')) {
    return '$base$normalizedRelative';
  }
  return '$base$sep$normalizedRelative';
}
