import 'dart:io';

import 'package:create_flutter_app/logger.dart';
import 'package:create_flutter_app/src/exceptions.dart';
import 'package:create_flutter_app/src/process_runner.dart';
import 'package:create_flutter_app/src/spinner.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cfa_runner_spinner_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('SystemProcessRunner', () {
    const runner = SystemProcessRunner();

    test('runs real process and captures stdout with exitCode 0', () async {
      final result = await runner.run(Platform.resolvedExecutable, [
        '--version',
      ]);
      expect(result.exitCode, equals(0));
      final combined = '${result.stdout}${result.stderr}';
      expect(combined, contains('Dart SDK version'));
    });

    test('respects workingDirectory', () async {
      final workDir = await Directory('${tempDir.path}/sub_dir').create();
      final script = File('${tempDir.path}/print_cwd.dart');
      await script.writeAsString('''
import 'dart:io';
void main() {
  stdout.write(Directory.current.path);
}
''');

      final result = await runner.run(Platform.resolvedExecutable, [
        'run',
        script.path,
      ], workingDirectory: workDir.path);
      expect(result.exitCode, equals(0));
      final actual =
          Directory(result.stdout.toString().trim()).resolveSymbolicLinksSync();
      final expected = workDir.resolveSymbolicLinksSync();
      expect(actual, equals(expected));
    });

    test('returns non-zero exitCode with captured stdout and stderr', () async {
      final script = File('${tempDir.path}/fail_script.dart');
      await script.writeAsString('''
import 'dart:io';
void main() {
  stdout.writeln('out-line');
  stderr.writeln('err-line');
  exit(7);
}
''');

      final result = await runner.run(Platform.resolvedExecutable, [
        'run',
        script.path,
      ]);
      expect(result.exitCode, equals(7));
      expect(result.stdout.toString(), contains('out-line'));
      expect(result.stderr.toString(), contains('err-line'));
    });

    test(
      'throws ScaffoldException mentioning PATH for missing executable',
      () async {
        await expectLater(
          () => runner.run('cfa_definitely_missing_binary_xyz', const []),
          throwsA(
            isA<ScaffoldException>().having(
              (e) => e.message,
              'message',
              contains('PATH'),
            ),
          ),
        );
      },
    );

    test(
      'timeout kills sleeping subprocess promptly and throws ScaffoldException',
      () async {
        final script = File('${tempDir.path}/sleep_async.dart');
        await script.writeAsString('''
Future<void> main() async {
  await Future<void>.delayed(const Duration(seconds: 30));
}
''');

        final sw = Stopwatch()..start();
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
        sw.stop();
        expect(sw.elapsed, lessThan(const Duration(seconds: 10)));
      },
    );

    test('cancelActive terminates an active subprocess cleanly', () async {
      final script = File('${tempDir.path}/sleep_cancel.dart');
      await script.writeAsString('''
Future<void> main() async {
  await Future<void>.delayed(const Duration(seconds: 30));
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

  group('formatElapsed', () {
    test('formats sub-minute and minute-plus durations', () {
      expect(formatElapsed(Duration.zero), equals('0.0s'));
      expect(formatElapsed(const Duration(milliseconds: 1500)), equals('1.5s'));
      expect(
        formatElapsed(const Duration(milliseconds: 59900)),
        equals('59.9s'),
      );
      expect(formatElapsed(const Duration(seconds: 60)), equals('1m 0s'));
      expect(formatElapsed(const Duration(seconds: 125)), equals('2m 5s'));
    });
  });

  group('Spinner', () {
    test(
      'disabled spinner emits info on start/update, success/fail lines, and never leaks timers',
      () {
        final out = StringBuffer();
        final err = StringBuffer();
        final logger = Logger(
          out: out,
          err: err,
          useColorOut: false,
          useColorErr: false,
        );

        final spinner = Spinner('Step 1', logger: logger, enabled: false);
        expect(spinner.isRunning, isFalse);

        spinner.start();
        expect(spinner.isRunning, isTrue);
        spinner.start(); // idempotent while running
        spinner.update('Step 1 updated');
        spinner.succeed('Step 1 complete');
        expect(spinner.isRunning, isFalse);

        expect(
          out.toString(),
          contains('[INFO] Step 1\n[INFO] Step 1 updated\n'),
        );
        expect(out.toString(), contains('[✓] Step 1 complete ('));

        final failSpinner = Spinner('Step 2', logger: logger, enabled: false)
          ..start();
        failSpinner.fail('Step 2 broke');
        expect(failSpinner.isRunning, isFalse);
        expect(err.toString(), equals('[✗] Step 2 broke\n'));
      },
    );

    test(
      'enabled spinner renders ANSI frames, re-renders on update, and clears on stop/succeed/fail',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();
        final spinnerOut = StringBuffer();
        final logger = Logger(
          out: out,
          err: err,
          useColorOut: false,
          useColorErr: false,
        );

        final spinner = Spinner(
          'Working',
          logger: logger,
          enabled: true,
          out: spinnerOut,
          interval: const Duration(milliseconds: 10),
        )..start();
        expect(spinner.isRunning, isTrue);
        expect(spinnerOut.toString(), contains('\r\x1B[2K'));
        expect(spinnerOut.toString(), contains('Working'));

        spinner.update('Still working');
        await Future<void>.delayed(const Duration(milliseconds: 35));
        expect(spinnerOut.toString(), contains('Still working'));

        spinner.stop();
        expect(spinner.isRunning, isFalse);
        expect(spinnerOut.toString(), endsWith('\r\x1B[2K'));

        // succeed path
        final succeedOut = StringBuffer();
        final s2 = Spinner(
          'Building',
          logger: logger,
          enabled: true,
          out: succeedOut,
          interval: const Duration(milliseconds: 10),
        )..start();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        s2.succeed('Built');
        expect(s2.isRunning, isFalse);
        expect(succeedOut.toString(), endsWith('\r\x1B[2K'));
        expect(out.toString(), contains('[✓] Built ('));

        // fail path
        final failOut = StringBuffer();
        final s3 = Spinner(
          'Checking',
          logger: logger,
          enabled: true,
          out: failOut,
          interval: const Duration(milliseconds: 10),
        )..start();
        s3.fail('Check failed');
        expect(s3.isRunning, isFalse);
        expect(failOut.toString(), endsWith('\r\x1B[2K'));
        expect(err.toString(), contains('[✗] Check failed'));
      },
    );
  });
}
