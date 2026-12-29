import 'dart:io';

/// Defines the available state management options for the Flutter project.
enum StateManagementOption {
  /// No specific state management solution.
  none,

  /// Uses the `provider` package.
  provider,

  /// Uses the `flutter_riverpod` package.
  riverpod,

  /// Uses `flutter_riverpod` with `riverpod_annotation` / `riverpod_generator`.
  riverpodGen,

  /// Uses the `flutter_bloc` package.
  bloc,

  /// Uses the `signals_flutter` package.
  signals;

  /// Parses a state management option name or alias case-insensitively.
  ///
  /// Accepts canonical enum names (`none`, `provider`, `riverpod`,
  /// `riverpodGen`, `bloc`, `signals`) as well as kebab-case and snake_case
  /// aliases (`riverpod-gen`, `riverpod_gen`).
  ///
  /// Throws a [FormatException] if [value] does not match any supported option.
  static StateManagementOption parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'none' => StateManagementOption.none,
      'provider' => StateManagementOption.provider,
      'riverpod' => StateManagementOption.riverpod,
      'riverpodgen' ||
      'riverpod-gen' ||
      'riverpod_gen' => StateManagementOption.riverpodGen,
      'bloc' => StateManagementOption.bloc,
      'signals' => StateManagementOption.signals,
      _ =>
        throw FormatException(
          'Unknown state management option "$value". '
          'Allowed values: none, provider, riverpod, '
          'riverpodGen (riverpod-gen, riverpod_gen), bloc, signals.',
        ),
    };
  }
}

/// Defines the available routing options for the Flutter project.
enum RoutingOption {
  /// No specific routing solution (uses basic Navigator 1.0).
  none,

  /// Uses the `go_router` package for declarative routing.
  goRouter,

  /// Uses `go_router` with `go_router_builder` typed routes.
  goRouterTyped,

  /// Uses the `auto_route` package with code generation.
  autoRoute;

  /// Parses a routing option name or alias case-insensitively.
  ///
  /// Accepts canonical enum names (`none`, `goRouter`, `goRouterTyped`,
  /// `autoRoute`) as well as kebab-case and snake_case aliases (`go-router`,
  /// `go_router`, `go-router-typed`, `go_router_typed`, `auto-route`,
  /// `auto_route`).
  ///
  /// Throws a [FormatException] if [value] does not match any supported option.
  static RoutingOption parse(String value) {
    return switch (value.trim().toLowerCase()) {
      'none' => RoutingOption.none,
      'gorouter' || 'go-router' || 'go_router' => RoutingOption.goRouter,
      'goroutertyped' ||
      'go-router-typed' ||
      'go_router_typed' => RoutingOption.goRouterTyped,
      'autoroute' || 'auto-route' || 'auto_route' => RoutingOption.autoRoute,
      _ =>
        throw FormatException(
          'Unknown routing option "$value". '
          'Allowed values: none, goRouter (go-router, go_router), '
          'goRouterTyped (go-router-typed, go_router_typed), '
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

  /// Whether to include `google_fonts` for typography theming.
  final bool useGoogleFonts;

  /// Whether to create a `LocalStorageService` using `shared_preferences`.
  final bool createLocalStorageService;

  /// Whether to create a `SecureStorageService` using `flutter_secure_storage`.
  final bool createSecureStorageService;

  /// Whether to create a Drift SQLite `AppDatabase` scaffold.
  final bool useDrift;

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

  /// Optional list of target platforms passed to `flutter create --platforms`.
  final List<String>? platforms;

  /// Optional project description passed to `flutter create --description`.
  final String? description;

  /// When true, enables debug logging and full command output.
  final bool verbose;

  /// When true, suppresses informational output while preserving warnings and
  /// errors.
  final bool quiet;

  /// When true, disables ANSI color escape codes in CLI output.
  final bool noColor;

  /// Creates a new [Config] instance with the specified project preferences.
  const Config({
    required this.projectName,
    required this.stateManagement,
    required this.routing,
    required this.useFlexColorScheme,
    this.useGoogleFonts = false,
    required this.createLocalStorageService,
    this.createSecureStorageService = false,
    this.useDrift = false,
    required this.initializeSizeUtils,
    required this.initializeDotEnv,
    this.dryRun = false,
    this.outputDirectory,
    this.org,
    this.platforms,
    this.description,
    this.verbose = false,
    this.quiet = false,
    this.noColor = false,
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
  /// Pass `null` explicitly for [outputDirectory], [org], [platforms], or
  /// [description] to clear them.
  Config copyWith({
    String? projectName,
    StateManagementOption? stateManagement,
    RoutingOption? routing,
    bool? useFlexColorScheme,
    bool? useGoogleFonts,
    bool? createLocalStorageService,
    bool? createSecureStorageService,
    bool? useDrift,
    bool? initializeSizeUtils,
    bool? initializeDotEnv,
    bool? dryRun,
    Object? outputDirectory = _unset,
    Object? org = _unset,
    Object? platforms = _unset,
    Object? description = _unset,
    bool? verbose,
    bool? quiet,
    bool? noColor,
  }) {
    return Config(
      projectName: projectName ?? this.projectName,
      stateManagement: stateManagement ?? this.stateManagement,
      routing: routing ?? this.routing,
      useFlexColorScheme: useFlexColorScheme ?? this.useFlexColorScheme,
      useGoogleFonts: useGoogleFonts ?? this.useGoogleFonts,
      createLocalStorageService:
          createLocalStorageService ?? this.createLocalStorageService,
      createSecureStorageService:
          createSecureStorageService ?? this.createSecureStorageService,
      useDrift: useDrift ?? this.useDrift,
      initializeSizeUtils: initializeSizeUtils ?? this.initializeSizeUtils,
      initializeDotEnv: initializeDotEnv ?? this.initializeDotEnv,
      dryRun: dryRun ?? this.dryRun,
      outputDirectory:
          identical(outputDirectory, _unset)
              ? this.outputDirectory
              : outputDirectory as String?,
      org: identical(org, _unset) ? this.org : org as String?,
      platforms:
          identical(platforms, _unset)
              ? this.platforms
              : platforms as List<String>?,
      description:
          identical(description, _unset)
              ? this.description
              : description as String?,
      verbose: verbose ?? this.verbose,
      quiet: quiet ?? this.quiet,
      noColor: noColor ?? this.noColor,
    );
  }

  static bool _listEquals(List<String>? a, List<String>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Config &&
        other.projectName == projectName &&
        other.stateManagement == stateManagement &&
        other.routing == routing &&
        other.useFlexColorScheme == useFlexColorScheme &&
        other.useGoogleFonts == useGoogleFonts &&
        other.createLocalStorageService == createLocalStorageService &&
        other.createSecureStorageService == createSecureStorageService &&
        other.useDrift == useDrift &&
        other.initializeSizeUtils == initializeSizeUtils &&
        other.initializeDotEnv == initializeDotEnv &&
        other.dryRun == dryRun &&
        other.outputDirectory == outputDirectory &&
        other.org == org &&
        _listEquals(other.platforms, platforms) &&
        other.description == description &&
        other.verbose == verbose &&
        other.quiet == quiet &&
        other.noColor == noColor;
  }

  @override
  int get hashCode => Object.hash(
    projectName,
    stateManagement,
    routing,
    useFlexColorScheme,
    useGoogleFonts,
    createLocalStorageService,
    createSecureStorageService,
    useDrift,
    initializeSizeUtils,
    initializeDotEnv,
    dryRun,
    outputDirectory,
    org,
    platforms == null ? null : Object.hashAll(platforms!),
    description,
    verbose,
    quiet,
    noColor,
  );

  @override
  String toString() {
    final lines = [
      'Project: $projectName',
      if (outputDirectory != null && outputDirectory!.isNotEmpty)
        'Output Directory: $outputDirectory',
      if (org != null && org!.isNotEmpty) 'Organization: $org',
      if (platforms != null && platforms!.isNotEmpty)
        'Platforms: ${platforms!.join(', ')}',
      if (description != null && description!.isNotEmpty)
        'Description: $description',
      'State Management: ${stateManagement.name}',
      'Routing: ${routing.name}',
      'Use FlexColorScheme: ${useFlexColorScheme ? "Yes" : "No"}',
      'Use GoogleFonts: ${useGoogleFonts ? "Yes" : "No"}',
      'Create LocalStorageService: ${createLocalStorageService ? "Yes" : "No"}',
      'Create SecureStorageService: ${createSecureStorageService ? "Yes" : "No"}',
      'Use Drift: ${useDrift ? "Yes" : "No"}',
      'Initialize SizeUtils: ${initializeSizeUtils ? "Yes" : "No"}',
      'Initialize DotEnv: ${initializeDotEnv ? "Yes" : "No"}',
      'Dry Run: ${dryRun ? "Yes" : "No"}',
      'Verbose: ${verbose ? "Yes" : "No"}',
      'Quiet: ${quiet ? "Yes" : "No"}',
      'No Color: ${noColor ? "Yes" : "No"}',
    ];
    return lines.join('\n');
  }
}
