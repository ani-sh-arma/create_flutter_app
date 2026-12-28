import 'dart:async';
import 'dart:io';

import 'package:create_flutter_app/config.dart';
import 'package:create_flutter_app/logger.dart';
import 'package:create_flutter_app/src/exceptions.dart';
import 'package:create_flutter_app/src/file_patchers.dart';
import 'package:create_flutter_app/src/process_runner.dart';
import 'package:create_flutter_app/src/scaffold_plan.dart';

/// Scaffolds a new Flutter project based on the provided [config].
///
/// When [config.dryRun] is `true`, prints a preview built from
/// [buildScaffoldPlan] without modifying the file system or invoking any
/// external commands.
///
/// Orchestrates:
/// 1. `flutter create` with `--project-name`, optional `--org`, and target path.
/// 2. `flutter pub add` for runtime and dev dependencies.
/// 3. Writing generated files, `.gitkeep` placeholders for empty directories,
///    and patching `pubspec.yaml` / `.gitignore` when `.env` is enabled.
/// 4. `dart run build_runner build --delete-conflicting-outputs` (for AutoRoute).
/// 5. `dart format .`
///
/// Throws [ScaffoldException] on validation, filesystem, or command failures
/// and rolls back any newly created project directory.
Future<void> scaffoldProject(
  Config config, {
  ProcessRunner? processRunner,
  Logger? logger,
  bool handleSignals = true,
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

  if (FileSystemEntity.typeSync(projectPath) != FileSystemEntityType.notFound) {
    throw ScaffoldException(
      "A file or directory already exists at '$projectPath'. "
      'Please remove it or choose a different project name or output directory.',
    );
  }

  final outputDir = config.outputDirectory;
  if (outputDir != null && outputDir.isNotEmpty) {
    await Directory(outputDir).create(recursive: true);
  }

  var createdProjectDir = false;
  var cleaningUp = false;
  StreamSubscription<ProcessSignal>? sigintSubscription;

  if (handleSignals) {
    sigintSubscription = ProcessSignal.sigint.watch().listen((_) async {
      log.warning('Scaffolding cancelled. Cleaning up...');
      if (createdProjectDir && !cleaningUp) {
        cleaningUp = true;
        try {
          if (await projectDir.exists()) {
            await projectDir.delete(recursive: true);
            log.success('Cleaned up partial project directory.');
          }
        } on FileSystemException catch (e) {
          log.warning('Failed to clean up "$projectPath": ${e.message}');
        }
      }
      exit(130);
    });
  }

  try {
    log.info('Creating project at $projectPath...');
    createdProjectDir = true;
    await _createProject(config, runner, log);

    if (plan.runtimeDependencies.isNotEmpty ||
        plan.devDependencies.isNotEmpty) {
      log.info('Adding dependencies...');
      await _addDependencies(projectDir, plan, runner, log);
    }

    log.info('Generating project files...');
    await _writeProjectFiles(config, projectDir, plan, log);

    if (plan.runsBuildRunner) {
      log.info('Running build_runner...');
      await _runOrThrow(
        runner,
        'dart',
        ['run', 'build_runner', 'build', '--delete-conflicting-outputs'],
        workingDirectory: projectDir.path,
        errorTitle: 'Running build_runner failed',
        logger: log,
      );
    }

    log.info('Formatting project...');
    await _runOrThrow(
      runner,
      'dart',
      ['format', '.'],
      workingDirectory: projectDir.path,
      errorTitle: 'Formatting project failed',
      logger: log,
    );

    log.success('Project created successfully at $projectPath!');
    _printNextSteps(config, plan, log);
  } catch (e) {
    if (createdProjectDir && !cleaningUp) {
      cleaningUp = true;
      try {
        if (await projectDir.exists()) {
          await projectDir.delete(recursive: true);
          log.warning('Cleaned up partial project directory at $projectPath.');
        }
      } on FileSystemException catch (cleanupError) {
        log.warning(
          'Failed to clean up partial project directory "$projectPath": '
          '${cleanupError.message}',
        );
      }
    }

    if (e is ScaffoldException) rethrow;
    if (e is FileSystemException) {
      throw ScaffoldException(
        'File system error while scaffolding project.',
        details: e.message,
      );
    }
    rethrow;
  } finally {
    await sigintSubscription?.cancel();
  }
}

void _printDryRunSummary(Config config, ScaffoldPlan plan, Logger log) {
  log.plain('=== DRY RUN — nothing will be created ===');
  log.plain('');
  log.plain('Project name   : ${config.projectName}');
  log.plain('Target path    : ${config.projectPath}');
  if (config.org != null && config.org!.isNotEmpty) {
    log.plain('Organization   : ${config.org}');
  }
  log.plain('State mgmt     : ${config.stateManagement.name}');
  log.plain('Routing        : ${config.routing.name}');
  log.plain('FlexColorScheme: ${config.useFlexColorScheme}');
  log.plain('LocalStorage   : ${config.createLocalStorageService}');
  log.plain('SizeUtils      : ${config.initializeSizeUtils}');
  log.plain('DotEnv         : ${config.initializeDotEnv}');

  if (plan.runtimeDependencies.isNotEmpty) {
    log.plain('');
    log.plain('Runtime dependencies: ${plan.runtimeDependencies.join(', ')}');
  }
  if (plan.devDependencies.isNotEmpty) {
    log.plain('Dev dependencies    : ${plan.devDependencies.join(', ')}');
  }

  if (plan.runsBuildRunner) {
    log.plain('');
    log.plain(
      'Code generation     : dart run build_runner build --delete-conflicting-outputs',
    );
  }

  log.plain('');
  log.plain('Directories:');
  for (final dir in plan.standardDirectories) {
    final suffix =
        plan.emptyDirectoriesForGitkeep.contains(dir) ? ' (.gitkeep)' : '';
    log.plain('  ${config.projectPath}/$dir/$suffix');
  }

  log.plain('');
  log.plain('Files to generate:');
  for (final path in plan.filesToWrite.keys) {
    log.plain('  ${config.projectPath}/$path');
  }

  if (plan.filesToModify.isNotEmpty) {
    log.plain('');
    log.plain('Files to modify:');
    for (final path in plan.filesToModify) {
      log.plain('  ${config.projectPath}/$path');
    }
  }

  if (FileSystemEntity.typeSync(config.projectPath) !=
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
  Logger log,
) async {
  final args = <String>[
    'create',
    '--project-name',
    config.projectName,
    if (config.org != null && config.org!.isNotEmpty) ...['--org', config.org!],
    config.projectPath,
  ];

  await _runOrThrow(
    runner,
    'flutter',
    args,
    errorTitle: 'Creating project failed',
    logger: log,
  );
}

Future<void> _addDependencies(
  Directory projectDir,
  ScaffoldPlan plan,
  ProcessRunner runner,
  Logger log,
) async {
  if (plan.runtimeDependencies.isNotEmpty) {
    log.info(
      'Adding runtime dependencies: ${plan.runtimeDependencies.join(', ')}',
    );
    await _runOrThrow(
      runner,
      'flutter',
      ['pub', 'add', ...plan.runtimeDependencies],
      workingDirectory: projectDir.path,
      errorTitle: 'Adding runtime dependencies failed',
      logger: log,
    );
  }

  if (plan.devDependencies.isNotEmpty) {
    log.info('Adding dev dependencies: ${plan.devDependencies.join(', ')}');
    await _runOrThrow(
      runner,
      'flutter',
      ['pub', 'add', '--dev', ...plan.devDependencies],
      workingDirectory: projectDir.path,
      errorTitle: 'Adding dev dependencies failed',
      logger: log,
    );
  }
}

Future<void> _writeProjectFiles(
  Config config,
  Directory projectDir,
  ScaffoldPlan plan,
  Logger log,
) async {
  for (final entry in plan.filesToWrite.entries) {
    final file = File(_joinPath(projectDir.path, entry.key));
    await file.parent.create(recursive: true);
    await file.writeAsString(entry.value);
    log.debug('Generated: ${file.path}');
  }

  for (final relDir in plan.emptyDirectoriesForGitkeep) {
    final dir = Directory(_joinPath(projectDir.path, relDir));
    await dir.create(recursive: true);
    final gitkeep = File(_joinPath(dir.path, '.gitkeep'));
    if (!await gitkeep.exists()) {
      await gitkeep.create();
    }
    log.debug('Created empty directory placeholder: ${gitkeep.path}');
  }

  if (config.initializeDotEnv) {
    final pubspecFile = File(_joinPath(projectDir.path, 'pubspec.yaml'));
    if (!await pubspecFile.exists()) {
      throw ScaffoldException(
        'Expected pubspec.yaml at ${pubspecFile.path} to register .env asset.',
      );
    }
    final pubspecContent = await pubspecFile.readAsString();
    final updatedPubspec = addEnvAssetToPubspec(pubspecContent);
    await pubspecFile.writeAsString(updatedPubspec);
    log.debug('Patched: ${pubspecFile.path}');

    final gitignoreFile = File(_joinPath(projectDir.path, '.gitignore'));
    if (await gitignoreFile.exists()) {
      final existing = await gitignoreFile.readAsString();
      final updatedGitignore = addEnvToGitignore(existing);
      await gitignoreFile.writeAsString(updatedGitignore);
      log.debug('Patched: ${gitignoreFile.path}');
    } else {
      log.warning(
        'No .gitignore found at ${gitignoreFile.path}; skipped adding .env entries.',
      );
    }
  }
}

Future<void> _runOrThrow(
  ProcessRunner runner,
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  required String errorTitle,
  required Logger logger,
}) async {
  logger.debug('Running: $executable ${arguments.join(' ')}');
  final result = await runner.run(
    executable,
    arguments,
    workingDirectory: workingDirectory,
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
  log.plain('');
  log.plain('Next steps:');
  log.plain('  cd ${config.projectPath}');
  log.plain('  flutter run');
  if (config.initializeDotEnv) {
    log.plain(
      '  # Review .env and keep real secrets out of client builds (bundled as plaintext assets).',
    );
  }
  if (plan.runsBuildRunner) {
    log.plain(
      '  # After editing routes, re-run: dart run build_runner build --delete-conflicting-outputs',
    );
  }
}

String _joinPath(String base, String relative) {
  final sep = Platform.pathSeparator;
  final normalizedRelative = relative.replaceAll('/', sep);
  if (base.endsWith(sep) || base.endsWith('/')) {
    return '$base$normalizedRelative';
  }
  return '$base$sep$normalizedRelative';
}
