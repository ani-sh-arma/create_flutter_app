import 'dart:async';
import 'dart:io';

import 'package:create_flutter_app/logger.dart';

/// Formats [elapsed] as a compact human-readable duration (e.g. `1.4s` or
/// `2m 5s`).
String formatElapsed(Duration elapsed) {
  if (elapsed.inSeconds < 60) {
    final seconds = elapsed.inMilliseconds / 1000;
    return '${seconds.toStringAsFixed(1)}s';
  }
  final minutes = elapsed.inMinutes;
  final seconds = elapsed.inSeconds % 60;
  return '${minutes}m ${seconds}s';
}

/// Lightweight, zero-dependency, TTY-safe terminal spinner with elapsed time
/// tracking.
///
/// Animates only when [enabled] is `true` (defaulting to
/// `stdout.hasTerminal && logger.useColorOut && !logger.verbose && !logger.quiet`).
/// When disabled (non-TTY, CI, `--verbose`, `--quiet`, `--no-color`, tests),
/// emits a single clean line via [Logger.info] and never creates a [Timer].
class Spinner {
  static const List<String> _frames = [
    '⠋',
    '⠙',
    '⠹',
    '⠸',
    '⠼',
    '⠴',
    '⠦',
    '⠧',
    '⠇',
    '⠏',
  ];

  final Logger _logger;
  final StringSink _out;

  /// Whether animated terminal output is enabled for this spinner.
  final bool enabled;

  final Duration _interval;
  final Stopwatch _stopwatch = Stopwatch();

  String _message;
  Timer? _timer;
  int _frameIndex = 0;
  bool _running = false;

  /// Creates a [Spinner] for [message].
  Spinner(
    String message, {
    required Logger logger,
    bool? enabled,
    StringSink? out,
    Duration interval = const Duration(milliseconds: 80),
  }) : _message = message,
       _logger = logger,
       _out = out ?? stdout,
       _interval = interval,
       enabled =
           enabled ??
           (stdout.hasTerminal &&
               logger.useColorOut &&
               !logger.verbose &&
               !logger.quiet);

  /// Elapsed time tracked since [start] was called.
  Duration get elapsed => _stopwatch.elapsed;

  /// Whether the spinner is currently active.
  bool get isRunning => _running;

  /// Starts the spinner (or logs a single info line when disabled).
  void start() {
    if (_running) return;
    _running = true;
    _stopwatch
      ..reset()
      ..start();

    if (!enabled) {
      _logger.info(_message);
      return;
    }

    _render();
    _timer = Timer.periodic(_interval, (_) => _tick());
  }

  /// Updates the spinner message while running.
  void update(String message) {
    _message = message;
    if (!_running) return;

    if (!enabled) {
      _logger.info(_message);
      return;
    }
    _render();
  }

  /// Stops the spinner, cancels any active [Timer], and clears the spinner line
  /// when [enabled].
  void stop() {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    _timer = null;
    _stopwatch.stop();

    if (enabled) {
      _clearLine();
    }
  }

  /// Stops the spinner and logs a success message including elapsed time.
  void succeed([String? message]) {
    final finalMessage = message ?? _message;
    final wasRunning = _running;
    stop();
    if (wasRunning || message != null) {
      _logger.success('$finalMessage (${formatElapsed(_stopwatch.elapsed)})');
    }
  }

  /// Stops the spinner and, when [message] is supplied, logs it as an error.
  void fail([String? message]) {
    stop();
    if (message != null) {
      _logger.error(message);
    }
  }

  void _tick() {
    _frameIndex = (_frameIndex + 1) % _frames.length;
    _render();
  }

  void _render() {
    final frame = _frames[_frameIndex];
    final timer = '(${formatElapsed(elapsed)})';
    if (enabled) {
      _out.write(
        '\r\x1B[2K\x1B[96m$frame\x1B[0m $_message \x1B[90m$timer\x1B[0m',
      );
    } else {
      _out.write('\r\x1B[2K$frame $_message $timer');
    }
  }

  void _clearLine() {
    _out.write('\r\x1B[2K');
  }
}
