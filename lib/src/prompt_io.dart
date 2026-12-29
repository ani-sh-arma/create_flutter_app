import 'dart:io';

import 'cli_theme.dart';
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
  /// an empty line when [defaultValue] is set. When [description] is provided,
  /// renders a muted description beside each option.
  T askChoice<T>(
    String prompt,
    List<T> options, {
    required String Function(T) label,
    List<String> Function(T)? aliases,
    String Function(T)? description,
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
/// Renders a Clack-inspired vertical-rail wizard. If reading a line returns
/// `null` (EOF / Ctrl+D), throws [UserCancelledException] instead of crashing.
class StdPromptIO implements PromptIO {
  final String? Function() _readLine;
  final StringSink _out;
  final StringSink _err;
  final bool _isInteractive;
  final CliTheme _theme;

  /// Creates a [StdPromptIO] instance.
  ///
  /// Optional [readLine], [out], [err], [isInteractive], and [useColor]
  /// overrides can be supplied for testing. When [useColor] is omitted, ANSI
  /// colors are enabled only when writing to default `stdout` with ANSI
  /// support and `NO_COLOR` unset or empty.
  StdPromptIO({
    String? Function()? readLine,
    StringSink? out,
    StringSink? err,
    bool? isInteractive,
    bool? useColor,
  }) : _readLine = readLine ?? stdin.readLineSync,
       _out = out ?? stdout,
       _err = err ?? stderr,
       _isInteractive = isInteractive ?? stdin.hasTerminal,
       _theme = CliTheme(
         useColor:
             useColor ??
             (out == null &&
                 Platform.environment['NO_COLOR']?.isNotEmpty != true &&
                 stdout.supportsAnsiEscapes),
       );

  @override
  bool get isInteractive => _isInteractive;

  String _readOrCancel() {
    final line = _readLine();
    if (line == null) {
      throw const UserCancelledException('Input cancelled (EOF).');
    }
    return line;
  }

  void _writeConfirmation(String displayValue) {
    _out.writeln(
      '${_theme.dim('│')}  ${_theme.success('✓')} ${_theme.dim(displayValue)}',
    );
    _out.writeln(_theme.dim('│'));
  }

  void _writeValidationError(String message) {
    _err.writeln('${_theme.dim('│')}  ${_theme.error('✗ $message')}');
  }

  @override
  String askText(
    String prompt, {
    String? defaultValue,
    String? Function(String)? validate,
  }) {
    final suffix =
        (defaultValue != null && defaultValue.isNotEmpty)
            ? ' ${_theme.dim('[$defaultValue]')}'
            : '';

    while (true) {
      _out.write('${_theme.accent('◆')}  ${_theme.bold(prompt)}$suffix: ');
      final raw = _readOrCancel().trim();
      final value = raw.isEmpty && defaultValue != null ? defaultValue : raw;

      if (validate != null) {
        final error = validate(value);
        if (error != null) {
          _writeValidationError(error);
          continue;
        }
      }
      _writeConfirmation(value.isEmpty ? '(empty)' : value);
      return value;
    }
  }

  @override
  T askChoice<T>(
    String prompt,
    List<T> options, {
    required String Function(T) label,
    List<String> Function(T)? aliases,
    String Function(T)? description,
    T? defaultValue,
  }) {
    if (options.isEmpty) {
      throw ArgumentError.value(options, 'options', 'Must not be empty.');
    }

    final labels = [for (final option in options) label(option)];
    var maxSlotWidth = 0;
    for (var i = 0; i < options.length; i++) {
      final isDefault = defaultValue != null && options[i] == defaultValue;
      final slotWidth =
          labels[i].length + (isDefault ? ' (default)'.length : 0);
      if (slotWidth > maxSlotWidth) maxSlotWidth = slotWidth;
    }

    _out.writeln('${_theme.accent('◆')}  ${_theme.bold(prompt)}');
    final rail = _theme.dim('│');
    for (var i = 0; i < options.length; i++) {
      final option = options[i];
      final optionLabel = labels[i];
      final isDefault = defaultValue != null && option == defaultValue;
      final markerText = isDefault ? ' (default)' : '';
      final styledLabel = isDefault ? _theme.bold(optionLabel) : optionLabel;
      final styledMarker = isDefault ? _theme.accent(markerText) : '';
      final numTag = _theme.accent('${i + 1})');

      if (description != null) {
        final pad =
            ' ' * (maxSlotWidth - optionLabel.length - markerText.length);
        final descText = description(option);
        _out.writeln(
          '$rail  $numTag $styledLabel$styledMarker$pad ${_theme.dim('— $descText')}',
        );
      } else {
        _out.writeln('$rail  $numTag $styledLabel$styledMarker');
      }
    }

    final defaultIndex =
        defaultValue != null ? options.indexOf(defaultValue) : -1;
    final defaultHint =
        defaultIndex >= 0 ? ' ${_theme.dim('(${defaultIndex + 1})')}' : '';

    while (true) {
      _out.write(
        '${_theme.dim('└')}  Choose [1-${options.length}]$defaultHint: ',
      );
      final input = _readOrCancel().trim();

      if (input.isEmpty && defaultValue != null) {
        _writeConfirmation(label(defaultValue));
        return defaultValue;
      }

      final numeric = int.tryParse(input);
      if (numeric != null && numeric >= 1 && numeric <= options.length) {
        final chosen = options[numeric - 1];
        _writeConfirmation(labels[numeric - 1]);
        return chosen;
      }

      final lowered = input.toLowerCase();
      for (var i = 0; i < options.length; i++) {
        final option = options[i];
        if (labels[i].toLowerCase() == lowered) {
          _writeConfirmation(labels[i]);
          return option;
        }
        if (aliases != null &&
            aliases(option).any((alias) => alias.toLowerCase() == lowered)) {
          _writeConfirmation(labels[i]);
          return option;
        }
      }

      _writeValidationError(
        'Invalid choice "$input". '
        'Enter a number between 1 and ${options.length} or a valid option name.',
      );
    }
  }

  @override
  bool askBool(String prompt, {bool defaultValue = false}) {
    final hint = _theme.dim(defaultValue ? '[Y/n]' : '[y/N]');

    while (true) {
      _out.write('${_theme.accent('◆')}  ${_theme.bold(prompt)} $hint: ');
      final input = _readOrCancel().trim().toLowerCase();

      if (input.isEmpty) {
        _writeConfirmation(defaultValue ? 'Yes' : 'No');
        return defaultValue;
      }
      if (input == 'y' || input == 'yes') {
        _writeConfirmation('Yes');
        return true;
      }
      if (input == 'n' || input == 'no') {
        _writeConfirmation('No');
        return false;
      }

      _writeValidationError('Please answer yes (y) or no (n).');
    }
  }
}
