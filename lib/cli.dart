import 'package:args/args.dart';

import 'config.dart';
import 'logger.dart';
import 'src/cli_theme.dart';
import 'src/exceptions.dart';
import 'src/prompt_io.dart';
import 'src/scaffold_plan.dart';
import 'version.dart';

/// Reserved Dart keywords, built-in identifiers, and contextual keywords that
/// cannot be used as package names.
const _dartKeywords = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'with',
  'while',
  'yield',
};

/// Package names forbidden by convention or Flutter/Dart tooling.
///
/// `main` is retained to preserve existing test compatibility.
const _reservedPackageNames = {'flutter', 'dart', 'main'};

/// Reserved Windows device names that cannot be used as file or folder names.
const _windowsReservedNames = {
  'con',
  'prn',
  'aux',
  'nul',
  'com1',
  'com2',
  'com3',
  'com4',
  'com5',
  'com6',
  'com7',
  'com8',
  'com9',
  'lpt1',
  'lpt2',
  'lpt3',
  'lpt4',
  'lpt5',
  'lpt6',
  'lpt7',
  'lpt8',
  'lpt9',
};

/// Supported Flutter target platforms accepted by `--platforms`.
const _allowedPlatforms = {
  'android',
  'ios',
  'web',
  'linux',
  'macos',
  'windows',
};

const _allowedPlatformsList = 'android, ios, web, linux, macos, windows';

/// Maximum allowed length for a Flutter project name.
const _maxNameLength = 64;

bool _isLowerAscii(int c) => c >= 0x61 && c <= 0x7A;
bool _isUpperAscii(int c) => c >= 0x41 && c <= 0x5A;
bool _isDigitAscii(int c) => c >= 0x30 && c <= 0x39;

bool _isWhitespace(int c) {
  if (c <= 0x20) {
    return c == 0x20 || (c >= 0x09 && c <= 0x0D);
  }
  if (c < 0x85) return false;
  return c == 0x85 ||
      c == 0xA0 ||
      c == 0x1680 ||
      (c >= 0x2000 && c <= 0x200A) ||
      c == 0x2028 ||
      c == 0x2029 ||
      c == 0x202F ||
      c == 0x205F ||
      c == 0x3000 ||
      c == 0xFEFF;
}

int _skipWhitespace(String s, int start, int end) {
  var i = start;
  while (i < end && _isWhitespace(s.codeUnitAt(i))) {
    i++;
  }
  return i;
}

int _skipWhitespaceBack(String s, int start, int end) {
  var i = end;
  while (i > start && _isWhitespace(s.codeUnitAt(i - 1))) {
    i--;
  }
  return i;
}

/// Validates a project name string.
///
/// Returns `null` if the name is valid, otherwise returns a human-readable
/// error message describing why the name is invalid.
String? validateProjectName(String name) {
  final len = name.length;
  if (len == 0) return 'Project name cannot be empty.';
  if (len > _maxNameLength) {
    return 'Project name must be at most $_maxNameLength characters.';
  }

  var hasDash = false;
  var hasUpper = false;
  var hasInvalid = false;

  for (var i = 0; i < len; i++) {
    final c = name.codeUnitAt(i);
    if (c == 0x20) return 'Project name cannot contain spaces.';
    if (c == 0x2D) {
      hasDash = true;
    } else if (_isUpperAscii(c)) {
      hasUpper = true;
    } else if (!_isLowerAscii(c) && !_isDigitAscii(c) && c != 0x5F) {
      hasInvalid = true;
    }
  }

  if (hasDash) {
    return 'Project name cannot contain dashes — use underscores instead.';
  }
  if (hasUpper) {
    return 'Project name must be lowercase (Flutter requires snake_case).';
  }
  final first = name.codeUnitAt(0);
  if (_isDigitAscii(first)) {
    return 'Project name cannot start with a digit.';
  }
  if (hasInvalid || !_isLowerAscii(first)) {
    return 'Project name may only contain lowercase letters, digits, and underscores.';
  }
  if (_dartKeywords.contains(name)) {
    return '"$name" is a reserved Dart keyword and cannot be used as a project name.';
  }
  if (_reservedPackageNames.contains(name)) {
    return '"$name" is a reserved package name and cannot be used as a project name.';
  }
  if (_windowsReservedNames.contains(name)) {
    return '"$name" is a reserved Windows device name and cannot be used as a project name.';
  }
  return null;
}

/// Validates and normalizes a comma-separated `--platforms` value.
///
/// Allowed platforms: `android`, `ios`, `web`, `linux`, `macos`, `windows`.
/// Returns a record containing either the deduplicated normalized `platforms`
/// list or a human-readable `error` message.
({List<String>? platforms, String? error}) validatePlatforms(String raw) {
  final rawStart = _skipWhitespace(raw, 0, raw.length);
  final rawEnd = _skipWhitespaceBack(raw, rawStart, raw.length);
  if (rawStart == rawEnd) {
    return (platforms: null, error: 'Platforms cannot be empty.');
  }

  final seen = <String>{};
  var pos = rawStart;
  while (true) {
    final comma = raw.indexOf(',', pos);
    final segEnd = (comma == -1 || comma > rawEnd) ? rawEnd : comma;
    final start = _skipWhitespace(raw, pos, segEnd);
    final end = _skipWhitespaceBack(raw, start, segEnd);
    if (start == end) {
      return (
        platforms: null,
        error:
            'Platforms list "$raw" contains an empty entry. '
            'Allowed values: $_allowedPlatformsList.',
      );
    }

    var hasUpper = false;
    for (var i = start; i < end; i++) {
      final c = raw.codeUnitAt(i);
      if (_isUpperAscii(c) || c > 0x7F) {
        hasUpper = true;
        break;
      }
    }
    final slice = raw.substring(start, end);
    final platform = hasUpper ? slice.toLowerCase() : slice;

    if (!_allowedPlatforms.contains(platform)) {
      return (
        platforms: null,
        error:
            'Unknown platform "$platform". '
            'Allowed values: $_allowedPlatformsList.',
      );
    }
    seen.add(platform);

    if (comma == -1 || comma >= rawEnd) break;
    pos = comma + 1;
  }

  return (platforms: seen.toList(growable: false), error: null);
}

/// Validates that [name] does not collide with any package in [dependencies].
///
/// Returns `null` if there is no collision, otherwise returns a human-readable
/// error message.
String? validateProjectNameForDependencies(
  String name,
  Iterable<String> dependencies,
) {
  if (dependencies.contains(name)) {
    return 'Project name "$name" conflicts with selected dependency "$name". '
        'Please choose a different project name.';
  }
  return null;
}

/// Validates an organization identifier passed via `--org`.
///
/// Expects reverse-domain notation with at least two dot-separated segments,
/// where each segment starts with a lowercase letter and contains only
/// lowercase letters, digits, and underscores (for example, `com.example`).
///
/// Returns `null` if valid, otherwise returns a human-readable error message.
String? validateOrg(String org) {
  final len = org.length;
  if (len == 0) return 'Organization cannot be empty.';

  var hasDot = false;
  var validPattern = true;
  var atSegmentStart = true;

  for (var i = 0; i < len; i++) {
    final c = org.codeUnitAt(i);
    if (_isWhitespace(c)) {
      return 'Organization cannot contain spaces.';
    }
    if (c == 0x2E) {
      hasDot = true;
      if (atSegmentStart) validPattern = false;
      atSegmentStart = true;
    } else if (atSegmentStart) {
      if (!_isLowerAscii(c)) validPattern = false;
      atSegmentStart = false;
    } else if (!_isLowerAscii(c) && !_isDigitAscii(c) && c != 0x5F) {
      validPattern = false;
    }
  }

  if (!hasDot) {
    return 'Organization must use reverse-domain format with at least two segments (e.g., com.example).';
  }
  if (!validPattern || atSegmentStart) {
    return 'Organization must use reverse-domain format with lowercase letters, digits, and underscores, each segment starting with a letter (e.g., com.example).';
  }
  return null;
}

/// Builds and returns the [ArgParser] used by the CLI entry-point.
ArgParser buildArgParser() {
  return ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Show this help message and exit.',
    )
    ..addFlag(
      'version',
      abbr: 'v',
      negatable: false,
      help: 'Print the tool version and exit.',
    )
    ..addFlag(
      'dry-run',
      negatable: false,
      help:
          'Print what would be created without actually running any commands or writing any files.',
    )
    ..addFlag(
      'defaults',
      abbr: 'y',
      negatable: false,
      help: 'Use default values for any unspecified options without prompting.',
    )
    ..addFlag(
      'verbose',
      negatable: false,
      help: 'Enable debug logging and full command output.',
    )
    ..addFlag(
      'quiet',
      abbr: 'q',
      negatable: false,
      help: 'Suppress informational output (errors and warnings still shown).',
    )
    ..addFlag('no-color', negatable: false, help: 'Disable ANSI color output.')
    ..addOption(
      'name',
      abbr: 'n',
      help: 'Project name (snake_case). Skips the interactive name prompt.',
    )
    ..addOption(
      'output',
      abbr: 'o',
      help: 'Parent directory where the project folder will be created.',
    )
    ..addOption(
      'org',
      help: 'Organization in reverse-domain notation (e.g. com.example).',
    )
    ..addOption(
      'platforms',
      abbr: 'p',
      help:
          'Comma-separated target platforms (android,ios,web,linux,macos,windows).',
    )
    ..addOption(
      'description',
      abbr: 'd',
      help: 'Project description passed to flutter create --description.',
    )
    ..addOption(
      'state-management',
      abbr: 's',
      allowed: const [
        'none',
        'provider',
        'riverpod',
        'riverpodGen',
        'riverpod-gen',
        'riverpod_gen',
        'bloc',
        'signals',
      ],
      help:
          'State management solution to use '
          '(none, provider, riverpod, riverpodGen/riverpod-gen/riverpod_gen, bloc, signals).',
    )
    ..addOption(
      'routing',
      abbr: 'r',
      help:
          'Routing solution to use, case-insensitive '
          '(none, goRouter/go-router/go_router, '
          'goRouterTyped/go-router-typed/go_router_typed, '
          'autoRoute/auto-route/auto_route).',
    )
    ..addFlag(
      'flex-color-scheme',
      defaultsTo: false,
      help: 'Include flex_color_scheme for theming.',
    )
    ..addFlag(
      'google-fonts',
      defaultsTo: false,
      help: 'Include google_fonts for typography theming.',
    )
    ..addFlag(
      'local-storage',
      defaultsTo: false,
      help: 'Generate a LocalStorageService using shared_preferences.',
    )
    ..addFlag(
      'secure-storage',
      defaultsTo: false,
      help: 'Generate a SecureStorageService using flutter_secure_storage.',
    )
    ..addFlag(
      'drift',
      defaultsTo: false,
      help: 'Generate a Drift SQLite AppDatabase scaffold.',
    )
    ..addFlag(
      'size-utils',
      defaultsTo: false,
      help: 'Generate SizeUtils helper for responsive design.',
    )
    ..addFlag(
      'dotenv',
      defaultsTo: false,
      help: 'Generate a .env file and flutter_dotenv setup.',
    );
}

/// Resolves Flutter project configuration preferences from parsed [args] and,
/// when needed, interactive prompts via [io].
///
/// Throws [CliUsageException] for invalid CLI usage, invalid names/orgs,
/// dependency name collisions, or missing required flags in non-interactive
/// mode (unless `--defaults` / `-y` is passed).
///
/// Throws [UserCancelledException] if EOF is encountered while prompting.
Future<Config> promptUserPreferences(
  ArgResults args, {
  PromptIO? io,
  Logger? logger,
}) async {
  final promptIO = io ?? StdPromptIO();
  final log = logger ?? defaultLogger;

  // --- positional args vs --name ---
  final nameFlag = args['name'] as String?;
  if (args.rest.length > 1) {
    throw CliUsageException(
      'Unexpected positional arguments: ${args.rest.join(', ')}. '
      'Expected at most one project name.',
    );
  }
  if (args.rest.length == 1 && nameFlag != null) {
    throw CliUsageException(
      'Project name cannot be provided both positionally ("${args.rest.first}") '
      'and via --name ("$nameFlag").',
    );
  }
  final cliName = nameFlag ?? (args.rest.length == 1 ? args.rest.first : null);

  // --- validate --output ---
  final rawOutput = args['output'] as String?;
  final outputDirectory = rawOutput?.trim();
  if (rawOutput != null && outputDirectory!.isEmpty) {
    throw const CliUsageException('Output directory cannot be empty.');
  }

  // --- validate --org ---
  final org = args['org'] as String?;
  if (org != null) {
    final orgError = validateOrg(org);
    if (orgError != null) {
      throw CliUsageException(orgError);
    }
  }

  // --- validate --platforms ---
  List<String>? platforms;
  final rawPlatforms = args['platforms'] as String?;
  if (rawPlatforms != null) {
    final result = validatePlatforms(rawPlatforms);
    if (result.error != null) {
      throw CliUsageException(result.error!);
    }
    platforms = result.platforms;
  }

  // --- validate --description ---
  final rawDescription = args['description'] as String?;
  final description = rawDescription?.trim();
  if (rawDescription != null && description!.isEmpty) {
    throw const CliUsageException('Project description cannot be empty.');
  }

  // --- validate CLI-provided project name ---
  if (cliName != null) {
    final nameError = validateProjectName(cliName);
    if (nameError != null) {
      throw CliUsageException(nameError);
    }
  }

  final useDefaults = args['defaults'] as bool;
  final verbose = args['verbose'] as bool;
  final quiet = args['quiet'] as bool;
  final noColor = args['no-color'] as bool;

  // --- check whether interactive prompts are needed ---
  final missing = <String>[
    if (cliName == null) '--name (or positional project_name)',
    if (args['state-management'] == null) '--state-management',
    if (args['routing'] == null) '--routing',
    if (!args.wasParsed('flex-color-scheme')) '--[no-]flex-color-scheme',
    if (!args.wasParsed('google-fonts')) '--[no-]google-fonts',
    if (!args.wasParsed('local-storage')) '--[no-]local-storage',
    if (!args.wasParsed('secure-storage')) '--[no-]secure-storage',
    if (!args.wasParsed('drift')) '--[no-]drift',
    if (!args.wasParsed('size-utils')) '--[no-]size-utils',
    if (!args.wasParsed('dotenv')) '--[no-]dotenv',
  ];

  if (!useDefaults && missing.isNotEmpty && !promptIO.isInteractive) {
    throw CliUsageException(
      'Missing required options in non-interactive mode: ${missing.join(', ')}. '
      'Pass the missing flags or use --defaults (-y).',
    );
  }

  if (!useDefaults && promptIO.isInteractive && missing.isNotEmpty && !quiet) {
    final theme = CliTheme(useColor: !noColor && log.useColorOut);
    log.plain(theme.renderBanner(packageVersion));
    log.plain('');
  }

  // --- resolve project name ---
  var name =
      cliName ??
      (useDefaults
          ? 'my_project'
          : promptIO.askText(
            'Project Name',
            defaultValue: 'my_project',
            validate: validateProjectName,
          ));

  // --- resolve state management ---
  final StateManagementOption state;
  final rawState = args['state-management'] as String?;
  if (rawState != null) {
    try {
      state = StateManagementOption.parse(rawState);
    } on FormatException catch (e) {
      throw CliUsageException(e.message);
    }
  } else if (useDefaults) {
    state = StateManagementOption.none;
  } else {
    state = promptIO.askChoice<StateManagementOption>(
      'Choose state management:',
      StateManagementOption.values,
      label: (option) => option.name,
      aliases:
          (option) => switch (option) {
            StateManagementOption.riverpodGen => const [
              'riverpod-gen',
              'riverpod_gen',
            ],
            _ => const [],
          },
      description:
          (option) => switch (option) {
            StateManagementOption.none =>
              'No extra state management boilerplate',
            StateManagementOption.provider =>
              'Classic ChangeNotifier + MultiProvider',
            StateManagementOption.riverpod =>
              'Modern NotifierProvider (no codegen)',
            StateManagementOption.riverpodGen =>
              'Annotated @riverpod + build_runner',
            StateManagementOption.bloc => 'BLoC / Cubit with CounterCubit',
            StateManagementOption.signals =>
              'Fine-grained reactive SignalBuilder',
          },
      defaultValue: StateManagementOption.none,
    );
  }

  // --- resolve routing ---
  final RoutingOption routing;
  final rawRouting = args['routing'] as String?;
  if (rawRouting != null) {
    try {
      routing = RoutingOption.parse(rawRouting);
    } on FormatException catch (e) {
      throw CliUsageException(e.message);
    }
  } else if (useDefaults) {
    routing = RoutingOption.none;
  } else {
    routing = promptIO.askChoice<RoutingOption>(
      'Choose routing:',
      RoutingOption.values,
      label: (option) => option.name,
      aliases:
          (option) => switch (option) {
            RoutingOption.none => const [],
            RoutingOption.goRouter => const ['go-router', 'go_router'],
            RoutingOption.goRouterTyped => const [
              'go-router-typed',
              'go_router_typed',
            ],
            RoutingOption.autoRoute => const ['auto-route', 'auto_route'],
          },
      description:
          (option) => switch (option) {
            RoutingOption.none => 'Built-in Navigator 1.0',
            RoutingOption.goRouter => 'Declarative routing with go_router',
            RoutingOption.goRouterTyped =>
              'Type-safe @TypedGoRoute + build_runner',
            RoutingOption.autoRoute =>
              'Annotation-based routing + build_runner',
          },
      defaultValue: RoutingOption.none,
    );
  }

  // --- resolve boolean options ---
  final useFlexColorScheme =
      args.wasParsed('flex-color-scheme')
          ? args['flex-color-scheme'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Use flex_color_scheme for theming?',
            defaultValue: false,
          );

  final useGoogleFonts =
      args.wasParsed('google-fonts')
          ? args['google-fonts'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Use google_fonts for typography theming?',
            defaultValue: false,
          );

  final createLocalStorageService =
      args.wasParsed('local-storage')
          ? args['local-storage'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Create a LocalStorageService using shared_preferences?',
            defaultValue: false,
          );

  final createSecureStorageService =
      args.wasParsed('secure-storage')
          ? args['secure-storage'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Create a SecureStorageService using flutter_secure_storage?',
            defaultValue: false,
          );

  final useDrift =
      args.wasParsed('drift')
          ? args['drift'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Create a Drift SQLite AppDatabase scaffold?',
            defaultValue: false,
          );

  final initializeSizeUtils =
      args.wasParsed('size-utils')
          ? args['size-utils'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Initialize SizeUtils for responsive design?',
            defaultValue: false,
          );

  final initializeDotEnv =
      args.wasParsed('dotenv')
          ? args['dotenv'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Initialize flutter_dotenv for environment variables?',
            defaultValue: false,
          );

  var config = Config(
    projectName: name,
    stateManagement: state,
    routing: routing,
    useFlexColorScheme: useFlexColorScheme,
    useGoogleFonts: useGoogleFonts,
    createLocalStorageService: createLocalStorageService,
    createSecureStorageService: createSecureStorageService,
    useDrift: useDrift,
    initializeSizeUtils: initializeSizeUtils,
    initializeDotEnv: initializeDotEnv,
    dryRun: args['dry-run'] as bool,
    outputDirectory: outputDirectory,
    org: org,
    platforms: platforms,
    description: description,
    verbose: verbose,
    quiet: quiet,
    noColor: noColor,
  );

  // --- prevent self-collisions with selected dependencies ---
  final deps = selectedPackageNames(config);
  final depError = validateProjectNameForDependencies(name, deps);
  if (depError != null) {
    if (cliName == null && !useDefaults && promptIO.isInteractive) {
      log.warning(depError);
      name = promptIO.askText(
        'Project Name',
        validate: (candidate) {
          return validateProjectName(candidate) ??
              validateProjectNameForDependencies(candidate, deps);
        },
      );
      config = config.copyWith(projectName: name);
    } else {
      throw CliUsageException(depError);
    }
  }

  log.debug('Resolved configuration:\n$config');
  return config;
}
