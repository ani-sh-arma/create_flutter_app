/// Pure helpers for patching existing generated project files.
library;

final _flutterSectionRegex = RegExp(r'^flutter:\s*(?:#.*)?$');
final _activeAssetsRegex = RegExp(r'^(\s+)assets:\s*(?:#.*)?$');
final _flowEmptyAssetsRegex = RegExp(r'^(\s+)assets:\s*\[\s*\]\s*(?:#.*)?$');
final _commentedAssetsRegex = RegExp(r'^\s*#\s*assets:');
final _usesMaterialDesignRegex = RegExp(r'^\s+uses-material-design:');
final _envAssetEntryRegex = RegExp(
  r'''^\s*-\s*(?:["'])?(?:\./)?\.env(?:["'])?\s*(?:#.*)?$''',
);

/// Adds `- .env` as an asset under the `flutter:` section of [pubspecContent].
///
/// The operation is idempotent: if an active (uncommented) `- .env` or
/// `- ./.env` entry is already present under `flutter:` -> `assets:`,
/// [pubspecContent] is returned unchanged. Flow-style `assets: []` is expanded
/// into a multi-line block.
String addEnvAssetToPubspec(String pubspecContent) {
  final eol = pubspecContent.contains('\r\n') ? '\r\n' : '\n';
  final hadTrailingNewline = pubspecContent.endsWith('\n');
  final lines = pubspecContent.split(RegExp(r'\r?\n'));
  if (hadTrailingNewline && lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }

  final flutterIdx = lines.indexWhere(_flutterSectionRegex.hasMatch);
  if (flutterIdx == -1) {
    final buffer = StringBuffer();
    if (lines.isNotEmpty) {
      buffer.write(lines.join(eol));
      buffer.write(eol);
      if (lines.last.trim().isNotEmpty) {
        buffer.write(eol);
      }
    }
    buffer.write('flutter:$eol  assets:$eol    - .env$eol');
    return buffer.toString();
  }

  // Locate the exclusive end index of the top-level `flutter:` section.
  var sectionEnd = lines.length;
  for (var i = flutterIdx + 1; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }
    if (!line.startsWith(' ') && !line.startsWith('\t')) {
      sectionEnd = i;
      break;
    }
  }

  // Check for an existing active `assets:` section under `flutter:`.
  for (var i = flutterIdx + 1; i < sectionEnd; i++) {
    final flowEmptyMatch = _flowEmptyAssetsRegex.firstMatch(lines[i]);
    if (flowEmptyMatch != null) {
      final assetsIndent = flowEmptyMatch.group(1)!;
      final itemIndent =
          assetsIndent.contains('\t') ? '$assetsIndent\t' : '$assetsIndent  ';
      lines[i] = '${assetsIndent}assets:';
      lines.insert(i + 1, '$itemIndent- .env');
      return _joinLines(lines, eol, hadTrailingNewline: hadTrailingNewline);
    }

    final match = _activeAssetsRegex.firstMatch(lines[i]);
    if (match == null) continue;

    final assetsIndent = match.group(1)!;
    final assetsIndentWidth = _indentWidth(assetsIndent);
    var assetsEnd = sectionEnd;
    for (var j = i + 1; j < sectionEnd; j++) {
      final line = lines[j];
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        continue;
      }
      final leadingWidth = _indentWidth(line);
      if (leadingWidth < assetsIndentWidth) {
        assetsEnd = j;
        break;
      }
      if (leadingWidth == assetsIndentWidth && !trimmed.startsWith('-')) {
        assetsEnd = j;
        break;
      }
    }

    for (var j = i + 1; j < assetsEnd; j++) {
      if (_envAssetEntryRegex.hasMatch(lines[j])) {
        return pubspecContent;
      }
    }

    final itemIndent =
        assetsIndent.contains('\t') ? '$assetsIndent\t' : '$assetsIndent  ';
    lines.insert(i + 1, '$itemIndent- .env');
    return _joinLines(lines, eol, hadTrailingNewline: hadTrailingNewline);
  }

  // No active `assets:` section found. Insert right after
  // `uses-material-design:` when present, otherwise before a commented
  // `# assets:` block, or at the end of the `flutter:` section.
  var insertIdx = -1;
  var usesMaterialIdx = -1;
  var commentedAssetsIdx = -1;

  for (var i = flutterIdx + 1; i < sectionEnd; i++) {
    if (usesMaterialIdx == -1 && _usesMaterialDesignRegex.hasMatch(lines[i])) {
      usesMaterialIdx = i;
    }
    if (commentedAssetsIdx == -1 && _commentedAssetsRegex.hasMatch(lines[i])) {
      commentedAssetsIdx = i;
    }
  }

  final block = <String>['  assets:', '    - .env'];
  if (usesMaterialIdx != -1) {
    insertIdx = usesMaterialIdx + 1;
    lines.insertAll(insertIdx, block);
  } else if (commentedAssetsIdx != -1) {
    insertIdx = commentedAssetsIdx;
    lines.insertAll(insertIdx, block);
  } else {
    insertIdx = sectionEnd;
    while (insertIdx > flutterIdx + 1 && lines[insertIdx - 1].trim().isEmpty) {
      insertIdx--;
    }
    lines.insertAll(insertIdx, block);
  }

  return _joinLines(lines, eol, hadTrailingNewline: hadTrailingNewline);
}

/// Ensures `.env` and `*.env` are listed as active (uncommented) entries in
/// [gitignoreContent].
///
/// Recognizes `.env`, `/.env`, `**/.env`, and `.env*` as covering `.env`,
/// unless a subsequent negation line (`!.env` / `!/.env`) re-includes it.
/// Comment lines starting with `#` and partial matches like `.env.local` do not
/// satisfy the check.
String addEnvToGitignore(String gitignoreContent) {
  final eol = gitignoreContent.contains('\r\n') ? '\r\n' : '\n';
  final lines = gitignoreContent.split(RegExp(r'\r?\n'));

  var hasDotEnv = false;
  var hasWildcardEnv = false;

  for (final raw in lines) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }
    if (trimmed == '.env' ||
        trimmed == '/.env' ||
        trimmed == '**/.env' ||
        trimmed == '.env*') {
      hasDotEnv = true;
    } else if (trimmed == '!.env' || trimmed == '!/.env') {
      hasDotEnv = false;
    }
    if (trimmed == '*.env') {
      hasWildcardEnv = true;
    } else if (trimmed == '!*.env') {
      hasWildcardEnv = false;
    }
  }

  final missing = <String>[
    if (!hasDotEnv) '.env',
    if (!hasWildcardEnv) '*.env',
  ];

  if (missing.isEmpty) {
    return gitignoreContent;
  }

  final buffer = StringBuffer();
  if (gitignoreContent.isNotEmpty) {
    buffer.write(gitignoreContent);
    if (!gitignoreContent.endsWith('\n')) {
      buffer.write(eol);
    }
    if (!gitignoreContent.endsWith('\n\n') &&
        !gitignoreContent.endsWith('\r\n\r\n')) {
      buffer.write(eol);
    }
  }
  buffer.write('# Environment variables — never commit these.$eol');
  for (final entry in missing) {
    buffer.write('$entry$eol');
  }
  return buffer.toString();
}

int _indentWidth(String line) {
  var width = 0;
  for (var i = 0; i < line.length; i++) {
    final code = line.codeUnitAt(i);
    if (code == 0x20) {
      width += 1;
    } else if (code == 0x09) {
      width += 2;
    } else {
      break;
    }
  }
  return width;
}

String _joinLines(
  List<String> lines,
  String eol, {
  required bool hadTrailingNewline,
}) {
  final joined = lines.join(eol);
  return hadTrailingNewline ? '$joined$eol' : joined;
}
