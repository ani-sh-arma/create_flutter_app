import 'dart:math' as math;

final RegExp _ansiEscapeRegex = RegExp(r'\x1B\[[0-9;]*m');

/// Removes ANSI SGR escape sequences (`\x1B[...m`) from [text].
String stripAnsi(String text) => text.replaceAll(_ansiEscapeRegex, '');

/// Returns the visible character length of [text] after stripping ANSI escape
/// sequences.
int visibleLength(String text) => stripAnsi(text).runes.length;

/// Zero-dependency terminal styling and Unicode box-drawing toolkit.
///
/// When [useColor] is `false`, all styling helpers return their input text
/// unchanged without emitting any ANSI escape sequences.
class CliTheme {
  /// Whether ANSI color and text-style escape codes should be emitted.
  final bool useColor;

  /// Creates a [CliTheme].
  const CliTheme({this.useColor = false});

  String _wrap(String code, String text) {
    if (!useColor) return text;
    return '\x1B[${code}m$text\x1B[0m';
  }

  /// Styles [text] in bold bright cyan (`1;96`) for primary branding.
  String brand(String text) => _wrap('1;96', text);

  /// Styles [text] in cyan (`36`) for accents, commands, and highlights.
  String accent(String text) => _wrap('36', text);

  /// Styles [text] in bold (`1`).
  String bold(String text) => _wrap('1', text);

  /// Styles [text] in muted gray (`90`) for secondary text and borders.
  String dim(String text) => _wrap('90', text);

  /// Styles [text] in green (`32`) for success states and confirmations.
  String success(String text) => _wrap('32', text);

  /// Styles [text] in yellow (`33`) for warnings and caveats.
  String warning(String text) => _wrap('33', text);

  /// Styles [text] in bold red (`1;31`) for errors.
  String error(String text) => _wrap('1;31', text);

  /// Renders an enabled status badge (`● $label`) in green.
  String badgeEnabled(String label) => success('● $label');

  /// Renders a disabled status badge (`○ $label`) in muted gray.
  String badgeDisabled(String label) => dim('○ $label');

  /// Renders the CLI welcome banner box with the given [version].
  String renderBanner(String version) {
    final titleLine = '${brand('✦ create_flutter_app')}  ${dim('v$version')}';
    final subtitleLine = dim('Scaffold modern Flutter apps in seconds');
    return renderBox(lines: [titleLine, subtitleLine], minWidth: 48);
  }

  /// Renders a rounded Unicode box enclosing [lines], with an optional [title]
  /// embedded in the top border.
  ///
  /// Right-border padding is computed using [visibleLength] so borders remain
  /// aligned even when [lines] or [title] contain ANSI escape sequences.
  String renderBox({
    String? title,
    required List<String> lines,
    int minWidth = 48,
  }) {
    final hasTitle = title != null && title.isNotEmpty;
    final titleWidth = hasTitle ? visibleLength(title) : 0;

    var maxLineWidth = 0;
    for (final line in lines) {
      final length = visibleLength(line);
      if (length > maxLineWidth) maxLineWidth = length;
    }

    // Inner width counts characters between `╭` and `╮` (excluding corners).
    // Content lines use 2 spaces of left padding and at least 2 spaces right.
    // Titled top border uses `─ <title> <dashes>` with at least 2 right dashes.
    final minInnerFromBox = math.max(0, minWidth - 2);
    final minInnerFromContent = maxLineWidth + 4;
    final minInnerFromTitle = hasTitle ? titleWidth + 5 : 0;
    final innerWidth = math.max(
      minInnerFromBox,
      math.max(minInnerFromContent, minInnerFromTitle),
    );

    final buffer = StringBuffer();
    if (hasTitle) {
      final rightDashes = innerWidth - 3 - titleWidth;
      buffer.writeln(
        '${dim('╭─ ')}${accent(title)}${dim(' ${'─' * rightDashes}╮')}',
      );
    } else {
      buffer.writeln(dim('╭${'─' * innerWidth}╮'));
    }

    final side = dim('│');
    for (final line in lines) {
      final rightPad = innerWidth - 4 - visibleLength(line);
      buffer.writeln('$side  $line${' ' * rightPad}  $side');
    }

    buffer.write(dim('╰${'─' * innerWidth}╯'));
    return buffer.toString();
  }

  /// Formats aligned `Label : Value` lines padded to the widest label.
  List<String> renderKeyValueRows(List<(String label, String value)> rows) {
    if (rows.isEmpty) return const [];

    var maxLabelWidth = 0;
    for (final (label, _) in rows) {
      final width = visibleLength(label);
      if (width > maxLabelWidth) maxLabelWidth = width;
    }

    final separator = dim(':');
    return [
      for (final (label, value) in rows)
        '$label${' ' * (maxLabelWidth - visibleLength(label))}$separator $value',
    ];
  }
}
