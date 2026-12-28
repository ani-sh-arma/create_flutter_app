import 'package:args/args.dart';

import 'config.dart';
import 'logger.dart';
import 'src/exceptions.dart';
import 'src/prompt_io.dart';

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

/// Maximum allowed length for a Flutter project name.
const _maxNameLength = 64;

/// Allowed CLI values for `--routing` (canonical names plus aliases).
const _allowedRoutingValues = [
  'none',
  'goRouter',
  'autoRoute',
  'go-router',
  'auto-route',
  'go_router',
  'auto_route',
];

/// Validates a project name string.
///
/// Returns `null` if the name is valid, otherwise returns a human-readable
/// error message describing why the name is invalid.
String? validateProjectName(String name) {
  if (name.isEmpty) return 'Project name cannot be empty.';
  if (name.length > _maxNameLength) {
    return 'Project name must be at most $_maxNameLength characters.';
  }
  if (name.contains(' ')) return 'Project name cannot contain spaces.';
  if (name.contains('-')) {
    return 'Project name cannot contain dashes — use underscores instead.';
  }
  if (RegExp(r'[A-Z]').hasMatch(name)) {
    return 'Project name must be lowercase (Flutter requires snake_case).';
  }
  if (RegExp(r'^\d').hasMatch(name)) {
    return 'Project name cannot start with a digit.';
  }
  if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
    return 'Project name may only contain lowercase letters, digits, and underscores.';
  }
  if (_dartKeywords.contains(name)) {
    return '"$name" is a reserved Dart keyword and cannot be used as a project name.';
  }
  if (_reservedPackageNames.contains(name)) {
    return '"$name" is a reserved package name and cannot be used as a project name.';
  }
  return null;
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
  if (org.isEmpty) return 'Organization cannot be empty.';
  if (org.contains(RegExp(r'\s'))) {
    return 'Organization cannot contain spaces.';
  }
  if (!org.contains('.')) {
    return 'Organization must use reverse-domain format with at least two segments (e.g., com.example).';
  }
  if (!RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$').hasMatch(org)) {
    return 'Organization must use reverse-domain format with lowercase letters, digits, and underscores, each segment starting with a letter (e.g., com.example).';
  }
  return null;
}

/// Returns all runtime and dev dependencies implied by the selected options.
List<String> _selectedDependencies({
  required StateManagementOption stateManagement,
  required RoutingOption routing,
  required bool useFlexColorScheme,
  required bool createLocalStorageService,
  required bool initializeDotEnv,
}) {
  final deps = <String>[
    switch (stateManagement) {
      StateManagementOption.none => '',
      StateManagementOption.provider => 'provider',
      StateManagementOption.riverpod => 'flutter_riverpod',
      StateManagementOption.bloc => 'flutter_bloc',
    },
    switch (routing) {
      RoutingOption.none => '',
      RoutingOption.goRouter => 'go_router',
      RoutingOption.autoRoute => 'auto_route',
    },
  ]..removeWhere((dep) => dep.isEmpty);

  if (routing == RoutingOption.autoRoute) {
    deps.addAll(['auto_route_generator', 'build_runner']);
  }
  if (useFlexColorScheme) deps.add('flex_color_scheme');
  if (createLocalStorageService) deps.add('shared_preferences');
  if (initializeDotEnv) deps.add('flutter_dotenv');

  return deps;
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
      'state-management',
      abbr: 's',
      allowed: StateManagementOption.values.map((e) => e.name).toList(),
      help: 'State management solution to use.',
    )
    ..addOption(
      'routing',
      abbr: 'r',
      allowed: _allowedRoutingValues,
      help:
          'Routing solution to use (none, goRouter/go-router, autoRoute/auto-route).',
    )
    ..addFlag(
      'flex-color-scheme',
      defaultsTo: false,
      help: 'Include flex_color_scheme for theming.',
    )
    ..addFlag(
      'local-storage',
      defaultsTo: false,
      help: 'Generate a LocalStorageService using shared_preferences.',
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
  final outputDirectory = args['output'] as String?;
  if (outputDirectory != null && outputDirectory.trim().isEmpty) {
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

  // --- validate CLI-provided project name ---
  if (cliName != null) {
    final nameError = validateProjectName(cliName);
    if (nameError != null) {
      throw CliUsageException(nameError);
    }
  }

  final useDefaults = args['defaults'] as bool;
  final verbose = args['verbose'] as bool;

  // --- check whether interactive prompts are needed ---
  final missing = <String>[
    if (cliName == null) '--name (or positional project_name)',
    if (args['state-management'] == null) '--state-management',
    if (args['routing'] == null) '--routing',
    if (!args.wasParsed('flex-color-scheme')) '--[no-]flex-color-scheme',
    if (!args.wasParsed('local-storage')) '--[no-]local-storage',
    if (!args.wasParsed('size-utils')) '--[no-]size-utils',
    if (!args.wasParsed('dotenv')) '--[no-]dotenv',
  ];

  if (!useDefaults && missing.isNotEmpty && !promptIO.isInteractive) {
    throw CliUsageException(
      'Missing required options in non-interactive mode: ${missing.join(', ')}. '
      'Pass the missing flags or use --defaults (-y).',
    );
  }

  // --- resolve project name ---
  final name =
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
    state = StateManagementOption.values.firstWhere((e) => e.name == rawState);
  } else if (useDefaults) {
    state = StateManagementOption.none;
  } else {
    state = promptIO.askChoice<StateManagementOption>(
      'Choose state management:',
      StateManagementOption.values,
      label: (option) => option.name,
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

  final createLocalStorageService =
      args.wasParsed('local-storage')
          ? args['local-storage'] as bool
          : useDefaults
          ? false
          : promptIO.askBool(
            'Create a LocalStorageService using shared_preferences?',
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

  // --- prevent self-collisions with selected dependencies ---
  final deps = _selectedDependencies(
    stateManagement: state,
    routing: routing,
    useFlexColorScheme: useFlexColorScheme,
    createLocalStorageService: createLocalStorageService,
    initializeDotEnv: initializeDotEnv,
  );
  final depError = validateProjectNameForDependencies(name, deps);
  if (depError != null) {
    throw CliUsageException(depError);
  }

  final config = Config(
    projectName: name,
    stateManagement: state,
    routing: routing,
    useFlexColorScheme: useFlexColorScheme,
    createLocalStorageService: createLocalStorageService,
    initializeSizeUtils: initializeSizeUtils,
    initializeDotEnv: initializeDotEnv,
    dryRun: args['dry-run'] as bool,
    outputDirectory: outputDirectory,
    org: org,
    verbose: verbose,
  );

  log.debug('Resolved configuration:\n$config');
  return config;
}
