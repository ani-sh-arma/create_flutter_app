import 'dart:io';

import 'package:create_flutter_app/version.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late String dillPath;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('cfa_cli_e2e_');
    dillPath = '${tempDir.path}/cli.dill';
    final compile = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'kernel',
      'bin/create_flutter_app.dart',
      '-o',
      dillPath,
    ]);
    if (compile.exitCode != 0) {
      fail(
        'Failed to compile CLI kernel:\n'
        'stdout: ${compile.stdout}\nstderr: ${compile.stderr}',
      );
    }
  });

  tearDownAll(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<ProcessResult> runCli(
    List<String> args, {
    Map<String, String>? environment,
  }) {
    return Process.run(Platform.resolvedExecutable, [
      dillPath,
      ...args,
    ], environment: environment);
  }

  group('compiled CLI binary', () {
    test(
      '-h and --help exit 0 with examples, NO_COLOR, and exit codes',
      () async {
        for (final flag in const ['-h', '--help']) {
          final result = await runCli([flag]);
          expect(result.exitCode, equals(0), reason: 'flag=$flag');
          final stdoutText = result.stdout.toString();
          expect(stdoutText, contains('Examples:'));
          expect(stdoutText, contains('NO_COLOR'));
          expect(stdoutText, contains('Exit codes:'));
        }
      },
    );

    test('-v and --version exit 0 with packageVersion', () async {
      for (final flag in const ['-v', '--version']) {
        final result = await runCli([flag]);
        expect(result.exitCode, equals(0), reason: 'flag=$flag');
        expect(
          result.stdout.toString().trim(),
          equals('create_flutter_app v$packageVersion'),
        );
      }
    });

    test('unknown flag exits 64 with stderr and no stack trace', () async {
      final result = await runCli(['--unknown-flag']);
      expect(result.exitCode, equals(64));
      expect(result.stderr.toString(), isNotEmpty);
      expect(result.stderr.toString(), isNot(contains('#0')));
    });

    test(
      'invalid --state-management and --routing exit 64 without stack trace',
      () async {
        final badState = await runCli([
          'demo_app',
          '-y',
          '--state-management',
          'getx',
        ]);
        expect(badState.exitCode, equals(64));
        expect(badState.stderr.toString(), isNotEmpty);
        expect(badState.stderr.toString(), isNot(contains('#0')));

        final badRouting = await runCli([
          'demo_app',
          '-y',
          '--routing',
          'invalid_router',
        ]);
        expect(badRouting.exitCode, equals(64));
        expect(badRouting.stderr.toString(), contains('Unknown routing'));
        expect(badRouting.stderr.toString(), isNot(contains('#0')));
      },
    );

    test('invalid --name values exit 64 without stack trace', () async {
      for (final badName in const ['123bad', 'class', 'con']) {
        final result = await runCli(['-y', '--name', badName]);
        expect(result.exitCode, equals(64), reason: 'name=$badName');
        expect(result.stderr.toString(), isNotEmpty);
        expect(result.stderr.toString(), isNot(contains('#0')));
      }
    });

    test('invalid --org and --platforms exit 64 without stack trace', () async {
      final badOrg = await runCli(['demo_app', '-y', '--org', 'BadOrg']);
      expect(badOrg.exitCode, equals(64));
      expect(badOrg.stderr.toString(), contains('Organization'));
      expect(badOrg.stderr.toString(), isNot(contains('#0')));

      final badPlatforms = await runCli([
        'demo_app',
        '-y',
        '--platforms',
        'android,bogus',
      ]);
      expect(badPlatforms.exitCode, equals(64));
      expect(badPlatforms.stderr.toString(), contains('bogus'));
      expect(badPlatforms.stderr.toString(), isNot(contains('#0')));
    });

    test('empty --description and empty --output exit 64', () async {
      final badDesc = await runCli(['demo_app', '-y', '--description', '   ']);
      expect(badDesc.exitCode, equals(64));
      expect(badDesc.stderr.toString(), contains('description'));

      final badOutput = await runCli(['demo_app', '-y', '--output', '   ']);
      expect(badOutput.exitCode, equals(64));
      expect(badOutput.stderr.toString(), contains('Output directory'));
    });

    test(
      'duplicate positional + --name and extra positional args exit 64',
      () async {
        final dup = await runCli(['app_a', '--name', 'app_b', '-y']);
        expect(dup.exitCode, equals(64));
        expect(dup.stderr.toString(), isNotEmpty);

        final extra = await runCli(['a', 'b', '-y']);
        expect(extra.exitCode, equals(64));
        expect(extra.stderr.toString(), isNotEmpty);
      },
    );

    test('missing flags in non-interactive mode without -y exit 64', () async {
      final result = await runCli(['demo_app']);
      expect(result.exitCode, equals(64));
      expect(result.stderr.toString(), contains('non-interactive'));
    });

    test(
      '--dry-run -y with new libraries deduplicates build_runner and prints full plan',
      () async {
        final outDir = '${tempDir.path}/dry_run_new_libs';
        final result = await runCli([
          'new_libs_demo',
          '-y',
          '--dry-run',
          '--output',
          outDir,
          '--state-management',
          'riverpod-gen',
          '--routing',
          'go-router-typed',
          '--google-fonts',
          '--secure-storage',
          '--drift',
        ]);

        expect(result.exitCode, equals(0));
        final stdoutText = result.stdout.toString();
        expect(stdoutText, contains('riverpodGen'));
        expect(stdoutText, contains('goRouterTyped'));
        expect(stdoutText, contains('GoogleFonts    : ● Enabled'));
        expect(stdoutText, contains('SecureStorage  : ● Enabled'));
        expect(stdoutText, contains('Drift          : ● Enabled'));
        expect(stdoutText, contains('riverpod_annotation'));
        expect(stdoutText, contains('riverpod_generator'));
        expect(stdoutText, contains('go_router_builder'));
        expect(stdoutText, contains('google_fonts:^8.0.0'));
        expect(stdoutText, contains('flutter_secure_storage'));
        expect(stdoutText, contains('drift, drift_flutter'));
        expect(stdoutText, contains('drift_dev'));
        final buildRunnerCount =
            RegExp(r'build_runner:\^2\.4\.0').allMatches(stdoutText).length;
        expect(buildRunnerCount, equals(1));
        expect(Directory(outDir).existsSync(), isFalse);
      },
    );

    test(
      '--dry-run -y with all options exits 0, prints full plan, and creates no directory',
      () async {
        final outDir = '${tempDir.path}/dry_run_parent';
        final result = await runCli([
          'full_demo',
          '-y',
          '--dry-run',
          '--org',
          'com.example',
          '--platforms',
          'android,ios,web',
          '--description',
          'Full demo app',
          '--output',
          outDir,
          '--state-management',
          'riverpod',
          '--routing',
          'auto-route',
          '--flex-color-scheme',
          '--local-storage',
          '--size-utils',
          '--dotenv',
        ]);

        expect(result.exitCode, equals(0));
        final stdoutText = result.stdout.toString();
        expect(
          stdoutText,
          contains('=== DRY RUN — nothing will be created ==='),
        );
        expect(stdoutText, contains('full_demo'));
        expect(stdoutText, contains('com.example'));
        expect(stdoutText, contains('android, ios, web'));
        expect(stdoutText, contains('Full demo app'));
        expect(stdoutText, contains('riverpod'));
        expect(stdoutText, contains('autoRoute'));
        expect(stdoutText, contains('flex_color_scheme:^8.2.0'));
        expect(stdoutText, contains('shared_preferences:^2.3.0'));
        expect(stdoutText, contains('flutter_dotenv'));
        expect(stdoutText, contains('auto_route_generator'));
        expect(stdoutText, contains('build_runner:^2.4.0'));
        expect(stdoutText, contains('.env.example'));
        expect(Directory(outDir).existsSync(), isFalse);
      },
    );

    test('--verbose --dry-run -y writes [DEBUG] to stderr only', () async {
      final result = await runCli([
        'verbose_demo',
        '-y',
        '--dry-run',
        '--verbose',
      ]);
      expect(result.exitCode, equals(0));
      expect(result.stderr.toString(), contains('[DEBUG]'));
      expect(result.stdout.toString(), isNot(contains('[DEBUG]')));
    });

    test('--quiet --dry-run -y produces empty stdout and exit 0', () async {
      final result = await runCli(['quiet_demo', '-y', '--dry-run', '--quiet']);
      expect(result.exitCode, equals(0));
      expect(result.stdout.toString(), isEmpty);
    });

    test(
      '--no-color and NO_COLOR=1 emit zero ANSI escapes on stdout and stderr',
      () async {
        final flagRes = await runCli([
          'color_demo',
          '-y',
          '--dry-run',
          '--verbose',
          '--no-color',
        ]);
        expect(flagRes.exitCode, equals(0));
        expect(flagRes.stdout.toString(), isNot(contains('\x1B[')));
        expect(flagRes.stderr.toString(), isNot(contains('\x1B[')));

        final envRes = await runCli(
          ['color_demo', '-y', '--dry-run', '--verbose'],
          environment: {'NO_COLOR': '1'},
        );
        expect(envRes.exitCode, equals(0));
        expect(envRes.stdout.toString(), isNot(contains('\x1B[')));
        expect(envRes.stderr.toString(), isNot(contains('\x1B[')));
      },
    );

    test(
      'pre-existing target directory fails with exit 1, preserves files, and prints no stack trace',
      () async {
        final parentDir =
            await Directory('${tempDir.path}/exists_parent').create();
        final existing =
            await Directory('${parentDir.path}/taken_app').create();
        final sentinel = File('${existing.path}/keep.txt');
        await sentinel.writeAsString('untouched');

        final result = await runCli([
          'taken_app',
          '-y',
          '--output',
          parentDir.path,
        ]);

        expect(result.exitCode, equals(1));
        expect(result.stderr.toString(), contains('already exists'));
        expect(result.stderr.toString(), isNot(contains('#0')));
        expect(sentinel.existsSync(), isTrue);
        expect(await sentinel.readAsString(), equals('untouched'));
      },
    );
  });
}
