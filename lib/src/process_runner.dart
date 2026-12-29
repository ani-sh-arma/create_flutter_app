import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'exceptions.dart';

/// Abstraction over running external CLI processes so scaffolding can be
/// unit-tested without invoking the real `flutter` or `dart` binaries.
abstract class ProcessRunner {
  /// Executes [executable] with [arguments].
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Duration? timeout,
  });
}

/// Escapes shell metacharacters in [arguments] when invoking via `cmd.exe` on
/// Windows.
///
/// Carets (`^`) are used by `pub add` version constraints (for example
/// `flex_color_scheme:^8.2.0`) and would otherwise be interpreted as escape
/// characters by `cmd.exe`.
List<String> escapeShellArguments(
  List<String> arguments, {
  required bool isWindows,
}) {
  if (!isWindows) return arguments;
  return [for (final arg in arguments) arg.replaceAll('^', '^^')];
}

/// Formats diagnostic output from a failed [ProcessResult].
///
/// Returns trimmed `stderr`, falling back to trimmed `stdout` (or combining
/// both when both contain output) so diagnostics printed to stdout by tools
/// like `flutter` are never lost.
String formatProcessError(ProcessResult result) {
  final stderrText = result.stderr.toString().trim();
  final stdoutText = result.stdout.toString().trim();

  if (stderrText.isNotEmpty && stdoutText.isNotEmpty) {
    return '$stderrText\n$stdoutText';
  }
  if (stderrText.isNotEmpty) {
    return stderrText;
  }
  return stdoutText;
}

/// Production [ProcessRunner] backed by `dart:io`.
class SystemProcessRunner implements ProcessRunner {
  static final Set<Process> _activeProcesses = <Process>{};

  /// Creates a [SystemProcessRunner].
  const SystemProcessRunner();

  /// Kills any active child processes started by [SystemProcessRunner].
  ///
  /// On Windows, also attempts `taskkill /pid <pid> /T /F` best-effort to
  /// terminate child process trees spawned via `cmd.exe`.
  static Future<void> cancelActive() async {
    final active = List<Process>.of(_activeProcesses);
    _activeProcesses.clear();
    for (final process in active) {
      await _terminateProcess(process);
    }
  }

  static Future<void> _terminateProcess(Process process) async {
    if (Platform.isWindows) {
      try {
        await Process.run('taskkill', ['/pid', '${process.pid}', '/T', '/F']);
      } on ProcessException {
        // Fall back to Process.kill when taskkill is unavailable.
      }
    }
    process.kill();
  }

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Duration? timeout,
  }) async {
    final effectiveArgs = escapeShellArguments(
      arguments,
      isWindows: Platform.isWindows,
    );

    Process? process;
    try {
      process = await Process.start(
        executable,
        effectiveArgs,
        workingDirectory: workingDirectory,
        runInShell: Platform.isWindows,
      );
      _activeProcesses.add(process);

      const decoder = Utf8Decoder(allowMalformed: true);
      final stdoutFuture = process.stdout
          .transform(decoder)
          .join()
          .catchError((Object _) => '');
      final stderrFuture = process.stderr
          .transform(decoder)
          .join()
          .catchError((Object _) => '');

      late final int exitCode;
      try {
        final exitCodeFuture = process.exitCode;
        exitCode =
            timeout == null
                ? await exitCodeFuture
                : await exitCodeFuture.timeout(timeout);
      } on TimeoutException {
        await _terminateProcess(process);
        unawaited(stdoutFuture);
        unawaited(stderrFuture);
        throw ScaffoldException(
          'Command "$executable ${arguments.join(' ')}" timed out after '
          '${timeout?.inSeconds ?? 0}s.',
        );
      }

      final stdoutText = await stdoutFuture;
      final stderrText = await stderrFuture;
      return ProcessResult(process.pid, exitCode, stdoutText, stderrText);
    } on ProcessException catch (e) {
      throw ScaffoldException(
        'Failed to run "$executable". Ensure it is installed and available on PATH.',
        details: e.message,
      );
    } finally {
      if (process != null) {
        _activeProcesses.remove(process);
      }
    }
  }
}
