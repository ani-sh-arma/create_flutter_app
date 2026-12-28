import 'dart:io';

import 'package:create_flutter_app/config.dart';
import 'package:create_flutter_app/logger.dart';
import 'package:create_flutter_app/scaffolder.dart';
import 'package:create_flutter_app/src/exceptions.dart';
import 'package:create_flutter_app/src/process_runner.dart';
import 'package:test/test.dart';

class _RecordedCall {
  final String executable;
  final List<String> arguments;
  final String? workingDirectory;

  _RecordedCall(this.executable, this.arguments, this.workingDirectory);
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
    calls.add(_RecordedCall(executable, List.of(arguments), workingDirectory));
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
        expect(runner.calls, hasLength(5));
        expect(runner.calls[0].executable, equals('flutter'));
        expect(
          runner.calls[0].arguments,
          equals([
            'create',
            '--project-name',
            'demo_app',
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
          ]),
        );
        expect(runner.calls[1].workingDirectory, equals(expectedPath));
        expect(
          runner.calls[2].arguments,
          equals([
            'pub',
            'add',
            '--dev',
            'auto_route_generator',
            'build_runner:^2.4.0',
          ]),
        );
        expect(runner.calls[3].executable, equals('dart'));
        expect(
          runner.calls[3].arguments,
          equals([
            'run',
            'build_runner',
            'build',
            '--delete-conflicting-outputs',
          ]),
        );
        expect(runner.calls[4].executable, equals('dart'));
        expect(runner.calls[4].arguments, equals(['format', '.']));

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
  });
}
