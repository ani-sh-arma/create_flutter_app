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
  /// Creates a [SystemProcessRunner].
  const SystemProcessRunner();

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

    try {
      if (timeout == null) {
        return await Process.run(
          executable,
          effectiveArgs,
          workingDirectory: workingDirectory,
          runInShell: Platform.isWindows,
        );
      }

      final process = await Process.start(
        executable,
        effectiveArgs,
        workingDirectory: workingDirectory,
        runInShell: Platform.isWindows,
      );

      final stdoutFuture = process.stdout.transform(utf8.decoder).join();
      final stderrFuture = process.stderr.transform(utf8.decoder).join();

      late final int exitCode;
      try {
        exitCode = await process.exitCode.timeout(timeout);
      } on TimeoutException {
        process.kill();
        throw ScaffoldException(
          'Command "$executable ${arguments.join(' ')}" timed out after '
          '${timeout.inSeconds}s.',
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
    }
  }
}
