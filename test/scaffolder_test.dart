import 'dart:async';
import 'dart:io';

import 'package:create_flutter_app/config.dart';
import 'package:create_flutter_app/logger.dart';
import 'package:create_flutter_app/scaffolder.dart';
import 'package:create_flutter_app/src/exceptions.dart';
import 'package:create_flutter_app/src/process_runner.dart';
import 'package:create_flutter_app/src/spinner.dart';
import 'package:test/test.dart';

class _RecordedCall {
  final String executable;
  final List<String> arguments;
  final String? workingDirectory;
  final Duration? timeout;

  _RecordedCall(
    this.executable,
    this.arguments,
    this.workingDirectory,
    this.timeout,
  );
}

class _FakeProcessRunner implements ProcessRunner {
  final List<_RecordedCall> calls = [];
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
  }) {
    calls.add(
      _RecordedCall(executable, List.of(arguments), workingDirectory, timeout),
    );
    return onRun(executable, arguments, workingDirectory);
  }
}

Future<void> _simulateFlutterCreate(String projectPath) async {
  final dir = Directory(projectPath);
  await dir.create(recursive: true);
  await File('$projectPath/pubspec.yaml').writeAsString('''
name: demo_app
description: A new Flutter project.

flutter:
  uses-material-design: true

  # assets:
  #   - images/a_dot_burr.jpeg
''');
  await File('$projectPath/.gitignore').writeAsString('build/\n.dart_tool/\n');
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cfa_scaffolder_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('process_runner helpers', () {
    test('escapeShellArguments escapes carets only on Windows', () {
      const args = ['pub', 'add', 'flex_color_scheme:^8.2.0', 'go_router'];
      expect(escapeShellArguments(args, isWindows: false), equals(args));
      expect(
        escapeShellArguments(args, isWindows: true),
        equals(['pub', 'add', 'flex_color_scheme:^^8.2.0', 'go_router']),
      );
    });

    test(
      'formatProcessError prefers stderr, falls back to stdout, and combines both',
      () {
        expect(
          formatProcessError(ProcessResult(1, 1, 'out msg\n', 'err msg\n')),
          equals('err msg\nout msg'),
        );
        expect(
          formatProcessError(ProcessResult(1, 1, 'only stdout\n', '   ')),
          equals('only stdout'),
        );
        expect(
          formatProcessError(ProcessResult(1, 1, '', 'only stderr\n')),
          equals('only stderr'),
        );
      },
    );
  });

  group('scaffoldProject', () {
    test(
      'dry-run prints plan without invoking processes and warns when path exists',
      () async {
        final existing = Directory('${tempDir.path}/demo_app');
        await existing.create();

        final out = StringBuffer();
        final err = StringBuffer();
        final runner = _FakeProcessRunner((_, __, ___) async {
          fail('ProcessRunner should not be invoked during dry-run');
        });

        final config = Config(
          projectName: 'demo_app',
          outputDirectory: tempDir.path,
          org: 'com.example',
          stateManagement: StateManagementOption.riverpod,
          routing: RoutingOption.autoRoute,
          useFlexColorScheme: true,
          createLocalStorageService: true,
          initializeSizeUtils: true,
          initializeDotEnv: true,
          dryRun: true,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: out,
            err: err,
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );

        expect(runner.calls, isEmpty);
        final stdoutText = out.toString();
        expect(
          stdoutText,
          contains('=== DRY RUN — nothing will be created ==='),
        );
        expect(stdoutText, isNot(contains('[INFO]')));
        expect(stdoutText, contains('Organization   : com.example'));
        expect(stdoutText, contains('flex_color_scheme:^8.2.0'));
        expect(stdoutText, contains('GoogleFonts    : ○ Off'));
        expect(stdoutText, contains('SecureStorage  : ○ Off'));
        expect(stdoutText, contains('Drift          : ○ Off'));
        expect(stdoutText, contains('build_runner:^2.4.0'));
        expect(
          stdoutText,
          contains('dart run build_runner build --delete-conflicting-outputs'),
        );
        expect(stdoutText, contains('lib/features/ (.gitkeep)'));
        expect(stdoutText, contains('lib/constants/'));
        expect(stdoutText, isNot(contains('lib/constants/ (.gitkeep)')));
        expect(stdoutText, contains('.env.example'));
        expect(stdoutText, contains('pubspec.yaml'));
        expect(err.toString(), contains('already exists'));
      },
    );

    test(
      'happy path runs create, pub add, build_runner, format, and patches files',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'demo_app',
          outputDirectory: tempDir.path,
          org: 'com.example',
          stateManagement: StateManagementOption.provider,
          routing: RoutingOption.autoRoute,
          useFlexColorScheme: true,
          createLocalStorageService: true,
          initializeSizeUtils: true,
          initializeDotEnv: true,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: out,
            err: err,
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );

        final expectedPath = config.projectPath;
        expect(runner.calls, hasLength(4));
        expect(runner.calls[0].executable, equals('flutter'));
        expect(
          runner.calls[0].arguments,
          equals([
            'create',
            '--project-name',
            'demo_app',
            '--no-pub',
            '--org',
            'com.example',
            expectedPath,
          ]),
        );
        expect(runner.calls[1].executable, equals('flutter'));
        expect(
          runner.calls[1].arguments,
          equals([
            'pub',
            'add',
            'provider:^6.1.0',
            'auto_route',
            'flex_color_scheme:^8.2.0',
            'shared_preferences:^2.3.0',
            'flutter_dotenv',
            'dev:auto_route_generator',
            'dev:build_runner:^2.4.0',
          ]),
        );
        expect(runner.calls[1].workingDirectory, equals(expectedPath));
        expect(runner.calls[2].executable, equals('dart'));
        expect(
          runner.calls[2].arguments,
          equals([
            'run',
            'build_runner',
            'build',
            '--delete-conflicting-outputs',
          ]),
        );
        expect(runner.calls[3].executable, equals('dart'));
        expect(runner.calls[3].arguments, equals(['format', 'lib', 'test']));

        // Generated files and selective .gitkeep placement.
        expect(File('$expectedPath/lib/main.dart').existsSync(), isTrue);
        expect(File('$expectedPath/lib/home_page.dart').existsSync(), isTrue);
        expect(
          File('$expectedPath/test/widget_test.dart').existsSync(),
          isTrue,
        );
        expect(File('$expectedPath/.env').existsSync(), isTrue);
        expect(File('$expectedPath/.env.example').existsSync(), isTrue);
        expect(
          File('$expectedPath/lib/features/.gitkeep').existsSync(),
          isTrue,
        );
        expect(File('$expectedPath/lib/models/.gitkeep').existsSync(), isTrue);
        expect(
          File('$expectedPath/lib/constants/.gitkeep').existsSync(),
          isFalse,
        );
        expect(
          File('$expectedPath/lib/services/.gitkeep').existsSync(),
          isFalse,
        );
        expect(File('$expectedPath/lib/utils/.gitkeep').existsSync(), isFalse);

        // Patched pubspec.yaml and .gitignore.
        final pubspec = await File('$expectedPath/pubspec.yaml').readAsString();
        expect(pubspec, contains('  assets:\n    - .env\n'));
        final gitignore = await File('$expectedPath/.gitignore').readAsString();
        expect(gitignore, contains('\n.env\n*.env\n'));

        // HomePage composes AutoRoute + Provider.
        final homePage =
            await File('$expectedPath/lib/home_page.dart').readAsString();
        expect(homePage, contains('@RoutePage()'));
        expect(homePage, contains('Consumer<CounterProvider>'));

        // Output contains next steps.
        expect(out.toString(), contains('Next steps:'));
        expect(out.toString(), contains('cd $expectedPath'));
        expect(out.toString(), contains('flutter run'));
        expect(
          out.toString(),
          contains(
            'After modifying annotated routes, providers, or database tables, re-run: dart run build_runner build --delete-conflicting-outputs',
          ),
        );
      },
    );

    test('refuses to overwrite existing directory or regular file', () async {
      final existingDir = Directory('${tempDir.path}/existing_dir');
      await existingDir.create();
      final sentinel = File('${existingDir.path}/keep.txt');
      await sentinel.writeAsString('do not delete');

      final existingFile = File('${tempDir.path}/existing_file');
      await existingFile.writeAsString('regular file');

      final runner = _FakeProcessRunner((_, __, ___) async {
        fail('ProcessRunner should not be called when target already exists');
      });

      final dirConfig = Config(
        projectName: 'existing_dir',
        outputDirectory: tempDir.path,
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      );

      await expectLater(
        () => scaffoldProject(
          dirConfig,
          processRunner: runner,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
          handleSignals: false,
        ),
        throwsA(isA<ScaffoldException>()),
      );
      expect(await existingDir.exists(), isTrue);
      expect(await sentinel.readAsString(), equals('do not delete'));

      final fileConfig = dirConfig.copyWith(projectName: 'existing_file');
      await expectLater(
        () => scaffoldProject(
          fileConfig,
          processRunner: runner,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
          handleSignals: false,
        ),
        throwsA(isA<ScaffoldException>()),
      );
      expect(await existingFile.exists(), isTrue);
      expect(await existingFile.readAsString(), equals('regular file'));
    });

    test(
      'rolls back newly created directory and preserves stdout error on failure',
      () async {
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
            return ProcessResult(1, 0, 'created', '');
          }
          if (exe == 'flutter' && args.first == 'pub') {
            return ProcessResult(
              1,
              1,
              'Could not resolve version constraint.',
              '',
            );
          }
          return ProcessResult(1, 0, '', '');
        });

        final config = Config(
          projectName: 'failing_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.provider,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(out: StringBuffer(), err: StringBuffer()),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.details,
              'details',
              contains('Could not resolve version constraint.'),
            ),
          ),
        );

        expect(await Directory(config.projectPath).exists(), isFalse);
      },
    );

    test(
      'patches pubspec.yaml and writes .env before flutter pub add runs',
      () async {
        String? pubspecDuringPubAdd;
        bool? envExistsDuringPubAdd;

        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          if (exe == 'flutter' && args.first == 'pub' && args[1] == 'add') {
            pubspecDuringPubAdd ??=
                await File('$cwd/pubspec.yaml').readAsString();
            envExistsDuringPubAdd ??= File('$cwd/.env').existsSync();
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'env_first_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.provider,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: true,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
          handleSignals: false,
        );

        expect(pubspecDuringPubAdd, contains('  assets:\n    - .env\n'));
        expect(envExistsDuringPubAdd, isTrue);
      },
    );

    test(
      'passes --platforms, --description, and commandTimeout to runner',
      () async {
        final out = StringBuffer();
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'platform_app',
          outputDirectory: tempDir.path,
          platforms: const ['android', 'ios', 'web'],
          description: 'My cool app',
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        const customTimeout = Duration(seconds: 42);
        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: out,
            err: StringBuffer(),
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
          commandTimeout: customTimeout,
        );

        expect(
          runner.calls.first.arguments,
          equals([
            'create',
            '--project-name',
            'platform_app',
            '--platforms',
            'android,ios,web',
            '--description',
            'My cool app',
            config.projectPath,
          ]),
        );
        expect(runner.calls.first.timeout, equals(customTimeout));
        expect(runner.calls.last.timeout, equals(customTimeout));
        expect(out.toString(), contains('[1/3]'));
        expect(out.toString(), contains('[3/3]'));
        expect(
          out.toString(),
          matches(RegExp(r'Project created successfully at .* in \d+\.\ds!')),
        );
      },
    );

    test(
      'refuses dangling symlink and non-directory outputDirectory',
      () async {
        final linkPath = '${tempDir.path}/dangling_app';
        final danglingLink = Link(linkPath);
        await danglingLink.create('${tempDir.path}/does_not_exist');

        final runner = _FakeProcessRunner((_, __, ___) async {
          fail('ProcessRunner should not be invoked');
        });

        final linkConfig = Config(
          projectName: 'dangling_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            linkConfig,
            processRunner: runner,
            logger: Logger(out: StringBuffer(), err: StringBuffer()),
            handleSignals: false,
          ),
          throwsA(isA<ScaffoldException>()),
        );
        expect(
          FileSystemEntity.typeSync(linkPath, followLinks: false),
          equals(FileSystemEntityType.link),
        );

        final outputFile = File('${tempDir.path}/not_a_dir');
        await outputFile.writeAsString('keep me');
        final badOutputConfig = linkConfig.copyWith(
          projectName: 'child_app',
          outputDirectory: outputFile.path,
        );
        await expectLater(
          () => scaffoldProject(
            badOutputConfig,
            processRunner: runner,
            logger: Logger(out: StringBuffer(), err: StringBuffer()),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.message,
              'message',
              contains('not a directory'),
            ),
          ),
        );
        expect(await outputFile.readAsString(), equals('keep me'));
      },
    );

    test('shell-quotes cd command when project path has spaces', () async {
      final spacedDir = Directory('${tempDir.path}/my apps');
      await spacedDir.create();
      final out = StringBuffer();
      final runner = _FakeProcessRunner((exe, args, cwd) async {
        if (exe == 'flutter' && args.first == 'create') {
          await _simulateFlutterCreate(args.last);
        }
        return ProcessResult(1, 0, 'ok', '');
      });

      final config = Config(
        projectName: 'spaced_app',
        outputDirectory: spacedDir.path,
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      );

      await scaffoldProject(
        config,
        processRunner: runner,
        logger: Logger(
          out: out,
          err: StringBuffer(),
          useColorOut: false,
          useColorErr: false,
        ),
        handleSignals: false,
      );

      expect(out.toString(), contains('cd "${config.projectPath}"'));
    });

    test(
      'failure at flutter create rolls back partial directory and handles absent directory',
      () async {
        // Case A: flutter create created a partial dir before failing.
        final partialRunner = _FakeProcessRunner((exe, args, cwd) async {
          await Directory(args.last).create(recursive: true);
          return ProcessResult(1, 1, '', 'flutter create crashed');
        });
        final config = Config(
          projectName: 'create_fail_partial',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );
        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: partialRunner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>()
                .having((e) => e.message, 'message', contains('Creating'))
                .having(
                  (e) => e.details,
                  'details',
                  contains('flutter create crashed'),
                ),
          ),
        );
        expect(await Directory(config.projectPath).exists(), isFalse);

        // Case B: flutter create failed before creating any directory.
        final noDirRunner = _FakeProcessRunner((exe, args, cwd) async {
          return ProcessResult(1, 1, '', 'sdk unavailable');
        });
        final configNoDir = config.copyWith(projectName: 'create_fail_nodir');
        await expectLater(
          () => scaffoldProject(
            configNoDir,
            processRunner: noDirRunner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.details,
              'details',
              contains('sdk unavailable'),
            ),
          ),
        );
        expect(await Directory(configNoDir.projectPath).exists(), isFalse);
      },
    );

    test(
      'failure at combined flutter pub add with dev: deps rolls back newly created project dir',
      () async {
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
            return ProcessResult(1, 0, 'created', '');
          }
          if (exe == 'flutter' &&
              args.length >= 3 &&
              args[0] == 'pub' &&
              args[1] == 'add' &&
              args.any((arg) => arg.startsWith('dev:'))) {
            return ProcessResult(1, 1, '', 'dev dep resolution failed');
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'dev_dep_fail',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.autoRoute,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.details,
              'details',
              contains('dev dep resolution failed'),
            ),
          ),
        );
        expect(await Directory(config.projectPath).exists(), isFalse);
      },
    );

    test(
      'failure at dart run build_runner rolls back newly created project dir',
      () async {
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          if (exe == 'dart' &&
              args.length >= 2 &&
              args[0] == 'run' &&
              args[1] == 'build_runner') {
            return ProcessResult(1, 1, '', 'build_runner conflict');
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'build_runner_fail',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.autoRoute,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>()
                .having((e) => e.message, 'message', contains('build_runner'))
                .having(
                  (e) => e.details,
                  'details',
                  contains('build_runner conflict'),
                ),
          ),
        );
        expect(await Directory(config.projectPath).exists(), isFalse);
      },
    );

    test(
      'failure at dart format lib test rolls back newly created project dir',
      () async {
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          if (exe == 'dart' && args.first == 'format') {
            return ProcessResult(1, 1, '', 'format failed');
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'format_fail',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>()
                .having((e) => e.message, 'message', contains('Formatting'))
                .having((e) => e.details, 'details', contains('format failed')),
          ),
        );
        expect(await Directory(config.projectPath).exists(), isFalse);
      },
    );

    test(
      'missing pubspec.yaml with initializeDotEnv throws ScaffoldException and rolls back',
      () async {
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await Directory(args.last).create(recursive: true);
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'no_pubspec_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: true,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.message,
              'message',
              contains('pubspec.yaml'),
            ),
          ),
        );
        expect(await Directory(config.projectPath).exists(), isFalse);
      },
    );

    test(
      'missing .gitignore with initializeDotEnv warns on stderr and still patches pubspec.yaml',
      () async {
        final err = StringBuffer();
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            final dir = Directory(args.last);
            await dir.create(recursive: true);
            await File('${args.last}/pubspec.yaml').writeAsString('''
name: no_gitignore_app

flutter:
  uses-material-design: true
''');
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'no_gitignore_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: true,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: StringBuffer(),
            err: err,
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );

        expect(err.toString(), contains('No .gitignore found'));
        final pubspec =
            await File('${config.projectPath}/pubspec.yaml').readAsString();
        expect(pubspec, contains('  assets:\n    - .env\n'));
      },
    );

    test(
      'ProcessException and ScaffoldException from runner propagate and roll back partial dir',
      () async {
        // ScaffoldException from runner.
        final scaffoldErrRunner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
            return ProcessResult(1, 0, 'ok', '');
          }
          throw const ScaffoldException(
            'Runner timed out',
            details: 'deadline exceeded',
          );
        });
        final config1 = Config(
          projectName: 'runner_scaffold_err',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.provider,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );
        await expectLater(
          () => scaffoldProject(
            config1,
            processRunner: scaffoldErrRunner,
            logger: Logger(out: StringBuffer(), err: StringBuffer()),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.message,
              'message',
              equals('Runner timed out'),
            ),
          ),
        );
        expect(await Directory(config1.projectPath).exists(), isFalse);

        // ProcessException from runner.
        final processErrRunner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
            return ProcessResult(1, 0, 'ok', '');
          }
          throw const ProcessException('flutter', ['pub', 'add'], 'not found');
        });
        final config2 = config1.copyWith(projectName: 'runner_process_err');
        await expectLater(
          () => scaffoldProject(
            config2,
            processRunner: processErrRunner,
            logger: Logger(out: StringBuffer(), err: StringBuffer()),
            handleSignals: false,
          ),
          throwsA(isA<ProcessException>()),
        );
        expect(await Directory(config2.projectPath).exists(), isFalse);
      },
    );

    test(
      'symlinked --output directory pointing to valid dir succeeds',
      () async {
        final realOut = Directory('${tempDir.path}/real_out');
        await realOut.create();
        final linkOut = Link('${tempDir.path}/linked_out');
        await linkOut.create(realOut.path);

        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'symlink_out_app',
          outputDirectory: linkOut.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: StringBuffer(),
            err: StringBuffer(),
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );

        expect(
          Directory('${realOut.path}/symlink_out_app').existsSync(),
          isTrue,
        );
        expect(
          File('${realOut.path}/symlink_out_app/lib/main.dart').existsSync(),
          isTrue,
        );
      },
    );

    test(
      'dangling symlink as --output throws ScaffoldException before creating anything',
      () async {
        final danglingOut = Link('${tempDir.path}/dangling_out');
        await danglingOut.create('${tempDir.path}/missing_target');

        final runner = _FakeProcessRunner((_, __, ___) async {
          fail('ProcessRunner should not be called for dangling --output');
        });

        final config = Config(
          projectName: 'app_under_dangling',
          outputDirectory: danglingOut.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(out: StringBuffer(), err: StringBuffer()),
            handleSignals: false,
          ),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.message,
              'message',
              contains('not a directory'),
            ),
          ),
        );
        expect(runner.calls, isEmpty);
        expect(
          Directory('${tempDir.path}/missing_target').existsSync(),
          isFalse,
        );
      },
    );

    test(
      'emits dynamic step counts [1/3]..[3/3], [1/4]..[4/4], [1/5]..[5/5] with elapsed time',
      () async {
        Future<String> runFor(Config config) async {
          final out = StringBuffer();
          final runner = _FakeProcessRunner((exe, args, cwd) async {
            if (exe == 'flutter' && args.first == 'create') {
              await _simulateFlutterCreate(args.last);
            }
            return ProcessResult(1, 0, 'ok', '');
          });
          await scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(
              out: out,
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          );
          return out.toString();
        }

        // Minimal: 3 steps.
        final out3 = await runFor(
          Config(
            projectName: 'steps_3',
            outputDirectory: tempDir.path,
            stateManagement: StateManagementOption.none,
            routing: RoutingOption.none,
            useFlexColorScheme: false,
            createLocalStorageService: false,
            initializeSizeUtils: false,
            initializeDotEnv: false,
          ),
        );
        for (var i = 1; i <= 3; i++) {
          expect(out3, contains('[$i/3]'));
        }
        expect(out3, isNot(contains('[4/')));
        expect(out3, matches(RegExp(r'in \d+\.\ds!')));

        // With deps: 4 steps.
        final out4 = await runFor(
          Config(
            projectName: 'steps_4',
            outputDirectory: tempDir.path,
            stateManagement: StateManagementOption.provider,
            routing: RoutingOption.none,
            useFlexColorScheme: false,
            createLocalStorageService: false,
            initializeSizeUtils: false,
            initializeDotEnv: false,
          ),
        );
        for (var i = 1; i <= 4; i++) {
          expect(out4, contains('[$i/4]'));
        }
        expect(out4, isNot(contains('[5/')));
        expect(out4, matches(RegExp(r'in \d+\.\ds!')));

        // With deps + build_runner: 5 steps.
        final out5 = await runFor(
          Config(
            projectName: 'steps_5',
            outputDirectory: tempDir.path,
            stateManagement: StateManagementOption.riverpod,
            routing: RoutingOption.autoRoute,
            useFlexColorScheme: false,
            createLocalStorageService: false,
            initializeSizeUtils: false,
            initializeDotEnv: false,
          ),
        );
        for (var i = 1; i <= 5; i++) {
          expect(out5, contains('[$i/5]'));
        }
        expect(out5, matches(RegExp(r'in \d+\.\ds!')));
      },
    );

    test(
      'quiet mode suppresses progress and next-steps on stdout while keeping warnings on stderr',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            final dir = Directory(args.last);
            await dir.create(recursive: true);
            await File('${args.last}/pubspec.yaml').writeAsString('''
name: quiet_app

flutter:
  uses-material-design: true
''');
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'quiet_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: true,
          quiet: true,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: out,
            err: err,
            quiet: true,
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );

        expect(out.toString(), isEmpty);
        expect(err.toString(), contains('No .gitignore found'));
      },
    );

    test(
      'minimal scaffold omits --org, --platforms, and --description args',
      () async {
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          if (exe == 'flutter' && args.first == 'create') {
            await _simulateFlutterCreate(args.last);
          }
          return ProcessResult(1, 0, 'ok', '');
        });

        final config = Config(
          projectName: 'minimal_app',
          outputDirectory: tempDir.path,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await scaffoldProject(
          config,
          processRunner: runner,
          logger: Logger(
            out: StringBuffer(),
            err: StringBuffer(),
            useColorOut: false,
            useColorErr: false,
          ),
          handleSignals: false,
        );

        expect(runner.calls, hasLength(2));
        expect(
          runner.calls.first.arguments,
          equals([
            'create',
            '--project-name',
            'minimal_app',
            config.projectPath,
          ]),
        );
        expect(runner.calls.first.arguments, isNot(contains('--no-pub')));
        expect(runner.calls.first.arguments, isNot(contains('--org')));
        expect(runner.calls.first.arguments, isNot(contains('--platforms')));
        expect(runner.calls.first.arguments, isNot(contains('--description')));
        expect(runner.calls[1].arguments, equals(['format', 'lib', 'test']));
      },
    );

    test(
      'minimal scaffold with outputDirectory null passes bare project name to flutter create',
      () async {
        const bareName = 'cfa_nonexistent_bare_check_xyz';
        final runner = _FakeProcessRunner((exe, args, cwd) async {
          return ProcessResult(1, 1, '', 'intentional stop');
        });

        const config = Config(
          projectName: bareName,
          stateManagement: StateManagementOption.none,
          routing: RoutingOption.none,
          useFlexColorScheme: false,
          createLocalStorageService: false,
          initializeSizeUtils: false,
          initializeDotEnv: false,
        );

        await expectLater(
          () => scaffoldProject(
            config,
            processRunner: runner,
            logger: Logger(
              out: StringBuffer(),
              err: StringBuffer(),
              useColorOut: false,
              useColorErr: false,
            ),
            handleSignals: false,
          ),
          throwsA(isA<ScaffoldException>()),
        );

        expect(runner.calls, hasLength(1));
        expect(
          runner.calls.first.arguments,
          equals(['create', '--project-name', bareName, bareName]),
        );
      },
    );
  });

  group('SystemProcessRunner', () {
    test('times out cleanly and throws ScaffoldException', () async {
      const runner = SystemProcessRunner();
      final script = File('${tempDir.path}/sleep_script.dart');
      await script.writeAsString('''
import 'dart:io';
void main() {
  stdout.writeln('starting');
  sleep(const Duration(seconds: 30));
}
''');

      await expectLater(
        () => runner.run(Platform.resolvedExecutable, [
          'run',
          script.path,
        ], timeout: const Duration(milliseconds: 250)),
        throwsA(
          isA<ScaffoldException>().having(
            (e) => e.message,
            'message',
            contains('timed out'),
          ),
        ),
      );
    });

    test('cancelActive terminates an active child process', () async {
      const runner = SystemProcessRunner();
      final script = File('${tempDir.path}/long_script.dart');
      await script.writeAsString('''
import 'dart:io';
void main() {
  sleep(const Duration(seconds: 30));
}
''');

      final future = runner.run(Platform.resolvedExecutable, [
        'run',
        script.path,
      ], timeout: const Duration(seconds: 15));

      await Future<void>.delayed(const Duration(milliseconds: 250));
      await SystemProcessRunner.cancelActive();
      final result = await future;
      expect(result.exitCode, isNot(0));
    });
  });

  group('Spinner', () {
    test('formatElapsed formats seconds and minutes', () {
      expect(formatElapsed(const Duration(milliseconds: 360)), equals('0.4s'));
      expect(
        formatElapsed(const Duration(milliseconds: 12300)),
        equals('12.3s'),
      );
      expect(formatElapsed(const Duration(seconds: 125)), equals('2m 5s'));
    });

    test('disabled mode emits single info line with no timer', () {
      final out = StringBuffer();
      final logger = Logger(
        out: out,
        err: StringBuffer(),
        useColorOut: false,
        useColorErr: false,
      );
      final spinner = Spinner('Working...', logger: logger, enabled: false)
        ..start();
      spinner.succeed('Done');

      expect(spinner.isRunning, isFalse);
      expect(out.toString(), contains('[INFO] Working...\n'));
      expect(out.toString(), contains('[✓] Done ('));
    });

    test('enabled mode renders frames and clears line on stop', () async {
      final out = StringBuffer();
      final spinnerOut = StringBuffer();
      final logger = Logger(
        out: out,
        err: StringBuffer(),
        useColorOut: false,
        useColorErr: false,
      );
      final spinner = Spinner(
        'Working...',
        logger: logger,
        enabled: true,
        out: spinnerOut,
        interval: const Duration(milliseconds: 10),
      )..start();
      await Future<void>.delayed(const Duration(milliseconds: 35));
      spinner.succeed('Finished');

      expect(spinner.isRunning, isFalse);
      expect(spinnerOut.toString(), contains('Working...'));
      expect(spinnerOut.toString(), contains('\r\x1B[2K'));
      expect(out.toString(), contains('[✓] Finished ('));
    });
  });
}
