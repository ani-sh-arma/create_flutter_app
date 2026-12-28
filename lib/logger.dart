import 'dart:io';

/// Configurable CLI logger with per-stream ANSI color support and verbosity
/// gating.
///
/// Informational and success messages are written to [out] (defaulting to
/// `stdout`). Warnings, errors, and debug messages are written to [err]
/// (defaulting to `stderr`).
class Logger {
  final StringSink _out;
  final StringSink _err;

  /// Whether [debug] messages are emitted.
  final bool verbose;

  /// Whether ANSI color codes are emitted to [out].
  final bool useColorOut;

  /// Whether ANSI color codes are emitted to [err].
  final bool useColorErr;

  /// Creates a [Logger].
  ///
  /// When [useColorOut] or [useColorErr] is omitted, color is enabled only when
  /// the corresponding standard stream supports ANSI escapes and the `NO_COLOR`
  /// environment variable is absent or empty.
  Logger({
    StringSink? out,
    StringSink? err,
    this.verbose = false,
    bool? useColorOut,
    bool? useColorErr,
  }) : _out = out ?? stdout,
       _err = err ?? stderr,
       useColorOut =
           useColorOut ?? (!_isNoColorSet() && stdout.supportsAnsiEscapes),
       useColorErr =
           useColorErr ?? (!_isNoColorSet() && stderr.supportsAnsiEscapes);

  static bool _isNoColorSet() =>
      Platform.environment['NO_COLOR']?.isNotEmpty == true;

  static String _colorize(String text, String ansiCode, bool enabled) {
    if (!enabled) return text;
    return '\x1B[${ansiCode}m$text\x1B[0m';
  }

  /// Logs an informational message to [out] in blue.
  void info(String message) {
    _out.writeln(_colorize('[INFO] $message', '34', useColorOut));
  }

  /// Logs a success message to [out] in green.
  void success(String message) {
    _out.writeln(_colorize('[✓] $message', '32', useColorOut));
  }

  /// Logs a warning message to [err] in yellow.
  void warning(String message) {
    _err.writeln(_colorize('[!] $message', '33', useColorErr));
  }

  /// Logs an error message to [err] in bold red.
  void error(String message) {
    _err.writeln(_colorize('[✗] $message', '1;31', useColorErr));
  }

  /// Logs a debug message to [err] in magenta when [verbose] is `true`.
  void debug(String message) {
    if (!verbose) return;
    _err.writeln(_colorize('[DEBUG] $message', '35', useColorErr));
  }

  /// Writes a plain line to [out] without any prefix or ANSI styling.
  void plain(String message) {
    _out.writeln(message);
  }
}

/// The default process-wide [Logger] instance used by top-level log helpers.
Logger defaultLogger = Logger();

/// Logs an informational message via [defaultLogger].
void logInfo(String message) => defaultLogger.info(message);

/// Logs a success message via [defaultLogger].
void logSuccess(String message) => defaultLogger.success(message);

/// Logs a warning message via [defaultLogger].
void logWarning(String message) => defaultLogger.warning(message);

/// Logs an error message via [defaultLogger].
void logError(String message) => defaultLogger.error(message);

/// Logs a debug message via [defaultLogger].
void logDebug(String message) => defaultLogger.debug(message);
