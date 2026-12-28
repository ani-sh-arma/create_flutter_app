import 'dart:io';

/// Defines the available state management options for the Flutter project.
enum StateManagementOption {
  /// No specific state management solution.
  none,

  /// Uses the `provider` package.
  provider,

  /// Uses the `flutter_riverpod` package.
  riverpod,

  /// Uses the `flutter_bloc` package.
  bloc,
}

/// Defines the available routing options for the Flutter project.
enum RoutingOption {
  /// No specific routing solution (uses basic Navigator 1.0).
  none,

  /// Uses the `go_router` package for declarative routing.
  goRouter,

  /// Uses the `auto_route` package with code generation.
  autoRoute;

  /// Parses a routing option name or alias case-insensitively.
  ///
  /// Accepts canonical enum names (`none`, `goRouter`, `autoRoute`) as well as
  /// kebab-case and snake_case aliases (`go-router`, `go_router`, `auto-route`,
  /// `auto_route`).
  ///
  /// Throws a [FormatException] if [value] does not match any supported option.
  static RoutingOption parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'none' => RoutingOption.none,
      'gorouter' || 'go-router' || 'go_router' => RoutingOption.goRouter,
      'autoroute' || 'auto-route' || 'auto_route' => RoutingOption.autoRoute,
      _ =>
        throw FormatException(
          'Unknown routing option "$value". '
          'Allowed values: none, goRouter (go-router, go_router), '
          'autoRoute (auto-route, auto_route).',
        ),
    };
  }
}

/// Represents the complete configuration for a new Flutter project.
///
/// This class holds all the choices made by the user through the CLI flags or
/// prompts, which are then used by the scaffolder to generate the project.
class Config {
  static const Object _unset = Object();

  /// The name of the Flutter project.
  final String projectName;

  /// The chosen state management solution.
  final StateManagementOption stateManagement;

  /// The chosen routing solution.
  final RoutingOption routing;

  /// Whether to include `flex_color_scheme` for theming.
  final bool useFlexColorScheme;

  /// Whether to create a `LocalStorageService` using `shared_preferences`.
  final bool createLocalStorageService;

  /// Whether to initialize `SizeUtils` for responsive design.
  final bool initializeSizeUtils;

  /// Whether to initialize `flutter_dotenv` for environment variables.
  final bool initializeDotEnv;

  /// When true, prints what would be created without actually running any
  /// commands or writing any files.
  final bool dryRun;

  /// Optional parent directory in which the project folder will be created.
  ///
  /// When `null` or empty, the project is created inside the current working
  /// directory.
  final String? outputDirectory;

  /// Optional reverse-domain organization identifier passed to
  /// `flutter create --org`.
  final String? org;

  /// When true, enables debug logging and full command output.
  final bool verbose;

  /// Creates a new [Config] instance with the specified project preferences.
  const Config({
    required this.projectName,
    required this.stateManagement,
    required this.routing,
    required this.useFlexColorScheme,
    required this.createLocalStorageService,
    required this.initializeSizeUtils,
    required this.initializeDotEnv,
    this.dryRun = false,
    this.outputDirectory,
    this.org,
    this.verbose = false,
  });

  /// The path to the generated project directory.
  ///
  /// Joins [outputDirectory] and [projectName] using [Platform.pathSeparator],
  /// or returns [projectName] when [outputDirectory] is `null` or empty.
  String get projectPath {
    final dir = outputDirectory;
    if (dir == null || dir.isEmpty) {
      return projectName;
    }
    final sep = Platform.pathSeparator;
    var normalizedDir = dir;
    while (normalizedDir.length > 1 &&
        (normalizedDir.endsWith(sep) || normalizedDir.endsWith('/'))) {
      normalizedDir = normalizedDir.substring(0, normalizedDir.length - 1);
    }
    if (normalizedDir.endsWith(sep) || normalizedDir.endsWith('/')) {
      return '$normalizedDir$projectName';
    }
    return '$normalizedDir$sep$projectName';
  }

  /// Returns a copy of this [Config] with the specified fields replaced.
  ///
  /// Pass `null` explicitly for [outputDirectory] or [org] to clear them.
  Config copyWith({
    String? projectName,
    StateManagementOption? stateManagement,
    RoutingOption? routing,
    bool? useFlexColorScheme,
    bool? createLocalStorageService,
    bool? initializeSizeUtils,
    bool? initializeDotEnv,
    bool? dryRun,
    Object? outputDirectory = _unset,
    Object? org = _unset,
    bool? verbose,
  }) {
    return Config(
      projectName: projectName ?? this.projectName,
      stateManagement: stateManagement ?? this.stateManagement,
      routing: routing ?? this.routing,
      useFlexColorScheme: useFlexColorScheme ?? this.useFlexColorScheme,
      createLocalStorageService:
          createLocalStorageService ?? this.createLocalStorageService,
      initializeSizeUtils: initializeSizeUtils ?? this.initializeSizeUtils,
      initializeDotEnv: initializeDotEnv ?? this.initializeDotEnv,
      dryRun: dryRun ?? this.dryRun,
      outputDirectory:
          identical(outputDirectory, _unset)
              ? this.outputDirectory
              : outputDirectory as String?,
      org: identical(org, _unset) ? this.org : org as String?,
      verbose: verbose ?? this.verbose,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Config &&
        other.projectName == projectName &&
        other.stateManagement == stateManagement &&
        other.routing == routing &&
        other.useFlexColorScheme == useFlexColorScheme &&
        other.createLocalStorageService == createLocalStorageService &&
        other.initializeSizeUtils == initializeSizeUtils &&
        other.initializeDotEnv == initializeDotEnv &&
        other.dryRun == dryRun &&
        other.outputDirectory == outputDirectory &&
        other.org == org &&
        other.verbose == verbose;
  }

  @override
  int get hashCode => Object.hash(
    projectName,
    stateManagement,
    routing,
    useFlexColorScheme,
    createLocalStorageService,
    initializeSizeUtils,
    initializeDotEnv,
    dryRun,
    outputDirectory,
    org,
    verbose,
  );

  @override
  String toString() {
    final lines = [
      'Project: $projectName',
      if (outputDirectory != null && outputDirectory!.isNotEmpty)
        'Output Directory: $outputDirectory',
      if (org != null && org!.isNotEmpty) 'Organization: $org',
      'State Management: ${stateManagement.name}',
      'Routing: ${routing.name}',
      'Use FlexColorScheme: ${useFlexColorScheme ? "Yes" : "No"}',
      'Create LocalStorageService: ${createLocalStorageService ? "Yes" : "No"}',
      'Initialize SizeUtils: ${initializeSizeUtils ? "Yes" : "No"}',
      'Initialize DotEnv: ${initializeDotEnv ? "Yes" : "No"}',
      'Dry Run: ${dryRun ? "Yes" : "No"}',
      'Verbose: ${verbose ? "Yes" : "No"}',
    ];
    return lines.join('\n');
  }
}
