import 'dart:io';

import 'exceptions.dart';

/// Abstraction for interactive CLI prompting, enabling EOF-safe input handling
/// and deterministic unit testing.
abstract class PromptIO {
  /// Whether the underlying input stream can interactively prompt the user.
  bool get isInteractive;

  /// Prompts the user for a text value.
  ///
  /// When [defaultValue] is provided, pressing Enter on an empty line returns
  /// [defaultValue]. When [validate] returns a non-null error message, the
  /// error is reported and the user is re-prompted.
  String askText(
    String prompt, {
    String? defaultValue,
    String? Function(String)? validate,
  });

  /// Prompts the user to choose one item from [options].
  ///
  /// Displays a 1-indexed numbered menu and accepts the item number, its label
  /// (case-insensitive), any alias returned by [aliases] (case-insensitive), or
  /// an empty line when [defaultValue] is set.
  T askChoice<T>(
    String prompt,
    List<T> options, {
    required String Function(T) label,
    List<String> Function(T)? aliases,
    T? defaultValue,
  });

  /// Prompts the user for a yes/no confirmation.
  ///
  /// Accepts `y`, `yes`, `n`, `no` (case-insensitive), or an empty line to
  /// accept [defaultValue].
  bool askBool(String prompt, {bool defaultValue = false});
}

/// Default [PromptIO] implementation backed by standard I/O streams.
///
/// If reading a line returns `null` (EOF / Ctrl+D), throws
/// [UserCancelledException] instead of crashing.
class StdPromptIO implements PromptIO {
  final String? Function() _readLine;
  final StringSink _out;
  final StringSink _err;
  final bool _isInteractive;

  /// Creates a [StdPromptIO] instance.
  ///
  /// Optional [readLine], [out], [err], and [isInteractive] overrides can be
  /// supplied for testing.
  StdPromptIO({
    String? Function()? readLine,
    StringSink? out,
    StringSink? err,
    bool? isInteractive,
  }) : _readLine = readLine ?? stdin.readLineSync,
       _out = out ?? stdout,
       _err = err ?? stderr,
       _isInteractive = isInteractive ?? stdin.hasTerminal;

  @override
  bool get isInteractive => _isInteractive;

  String _readOrCancel() {
    final line = _readLine();
    if (line == null) {
      throw const UserCancelledException('Input cancelled (EOF).');
    }
    return line;
  }

  @override
  String askText(
    String prompt, {
    String? defaultValue,
    String? Function(String)? validate,
  }) {
    final suffix =
        (defaultValue != null && defaultValue.isNotEmpty)
            ? ' [$defaultValue]'
            : '';

    while (true) {
      _out.write('$prompt$suffix: ');
      final raw = _readOrCancel().trim();
      final value = raw.isEmpty && defaultValue != null ? defaultValue : raw;

      if (validate != null) {
        final error = validate(value);
        if (error != null) {
          _err.writeln(error);
          continue;
        }
      }
      return value;
    }
  }

  @override
  T askChoice<T>(
    String prompt,
    List<T> options, {
    required String Function(T) label,
    List<String> Function(T)? aliases,
    T? defaultValue,
  }) {
    if (options.isEmpty) {
      throw ArgumentError.value(options, 'options', 'Must not be empty.');
    }

    _out.writeln(prompt);
    for (var i = 0; i < options.length; i++) {
      final option = options[i];
      final optionLabel = label(option);
      final marker =
          (defaultValue != null && option == defaultValue) ? ' (default)' : '';
      _out.writeln('  ${i + 1}) $optionLabel$marker');
    }

    final defaultIndex =
        defaultValue != null ? options.indexOf(defaultValue) : -1;
    final defaultHint = defaultIndex >= 0 ? ' (${defaultIndex + 1})' : '';

    while (true) {
      _out.write('Choose [1-${options.length}]$defaultHint: ');
      final input = _readOrCancel().trim();

      if (input.isEmpty && defaultValue != null) {
        return defaultValue;
      }

      final numeric = int.tryParse(input);
      if (numeric != null && numeric >= 1 && numeric <= options.length) {
        return options[numeric - 1];
      }

      final lowered = input.toLowerCase();
      for (final option in options) {
        if (label(option).toLowerCase() == lowered) {
          return option;
        }
        if (aliases != null &&
            aliases(option).any((alias) => alias.toLowerCase() == lowered)) {
          return option;
        }
      }

      _err.writeln(
        'Invalid choice "$input". '
        'Enter a number between 1 and ${options.length} or a valid option name.',
      );
    }
  }

  @override
  bool askBool(String prompt, {bool defaultValue = false}) {
    final hint = defaultValue ? '[Y/n]' : '[y/N]';

    while (true) {
      _out.write('$prompt $hint: ');
      final input = _readOrCancel().trim().toLowerCase();

      if (input.isEmpty) {
        return defaultValue;
      }
      if (input == 'y' || input == 'yes') {
        return true;
      }
      if (input == 'n' || input == 'no') {
        return false;
      }

      _err.writeln('Please answer yes (y) or no (n).');
    }
  }
}
