import 'package:create_flutter_app/config.dart';
import 'package:create_flutter_app/templates.dart';

/// Describes a pub package dependency and its optional version constraint.
class PackageSpec {
  /// The bare pub package name (e.g., `flex_color_scheme`).
  final String name;

  /// Optional version constraint (e.g., `^8.2.0`).
  final String? constraint;

  /// Whether this dependency belongs under `dev_dependencies`.
  final bool isDev;

  /// Creates a [PackageSpec].
  const PackageSpec(this.name, {this.constraint, this.isDev = false});

  /// Returns the argument string passed to `flutter pub add`.
  String get pubAddSpec => constraint == null ? name : '$name:$constraint';
}

/// Centralized package version pins used by generated Flutter projects.
abstract final class PackageVersions {
  /// `provider` runtime dependency.
  static const PackageSpec provider = PackageSpec(
    'provider',
    constraint: '^6.1.0',
  );

  /// `flutter_riverpod` runtime dependency.
  static const PackageSpec flutterRiverpod = PackageSpec('flutter_riverpod');

  /// `riverpod_annotation` runtime dependency.
  static const PackageSpec riverpodAnnotation = PackageSpec(
    'riverpod_annotation',
  );

  /// `riverpod_generator` dev dependency.
  static const PackageSpec riverpodGenerator = PackageSpec(
    'riverpod_generator',
    isDev: true,
  );

  /// `flutter_bloc` runtime dependency.
  static const PackageSpec flutterBloc = PackageSpec('flutter_bloc');

  /// `signals_flutter` runtime dependency.
  static const PackageSpec signalsFlutter = PackageSpec('signals_flutter');

  /// `go_router` runtime dependency.
  static const PackageSpec goRouter = PackageSpec('go_router');

  /// `go_router_builder` dev dependency.
  static const PackageSpec goRouterBuilder = PackageSpec(
    'go_router_builder',
    isDev: true,
  );

  /// `auto_route` runtime dependency.
  static const PackageSpec autoRoute = PackageSpec('auto_route');

  /// `auto_route_generator` dev dependency.
  static const PackageSpec autoRouteGenerator = PackageSpec(
    'auto_route_generator',
    isDev: true,
  );

  /// `build_runner` dev dependency.
  static const PackageSpec buildRunner = PackageSpec(
    'build_runner',
    constraint: '^2.4.0',
    isDev: true,
  );

  /// `flex_color_scheme` pinned to v8 so generated apps on Flutter 3.47+
  /// resolve v8.4.0 (`package:flutter/material.dart`) rather than v9.0.0
  /// (`package:material_ui`).
  static const PackageSpec flexColorScheme = PackageSpec(
    'flex_color_scheme',
    constraint: '^8.2.0',
  );

  /// `google_fonts` pinned to v8 (`^8.0.0`) so generated apps use
  /// `package:flutter/material.dart` rather than v9.0.0 (`package:material_ui`).
  static const PackageSpec googleFonts = PackageSpec(
    'google_fonts',
    constraint: '^8.0.0',
  );

  /// `shared_preferences` runtime dependency.
  static const PackageSpec sharedPreferences = PackageSpec(
    'shared_preferences',
    constraint: '^2.3.0',
  );

  /// `flutter_secure_storage` runtime dependency.
  static const PackageSpec flutterSecureStorage = PackageSpec(
    'flutter_secure_storage',
  );

  /// `drift` runtime dependency.
  static const PackageSpec drift = PackageSpec('drift');

  /// `drift_flutter` runtime dependency.
  static const PackageSpec driftFlutter = PackageSpec('drift_flutter');

  /// `drift_dev` dev dependency.
  static const PackageSpec driftDev = PackageSpec('drift_dev', isDev: true);

  /// `flutter_dotenv` runtime dependency.
  static const PackageSpec flutterDotEnv = PackageSpec('flutter_dotenv');
}

/// Standard `lib/` directories created in every scaffolded project.
const List<String> standardProjectDirectories = [
  'lib/features',
  'lib/models',
  'lib/services',
  'lib/utils',
  'lib/constants',
];

/// Returns all [PackageSpec]s (runtime and dev) selected by [config],
/// deduplicated by [PackageSpec.name] while preserving insertion order.
List<PackageSpec> selectedPackageSpecs(Config config) {
  final specs = <PackageSpec>[];
  final seen = <String>{};
  void add(PackageSpec spec) {
    if (seen.add(spec.name)) specs.add(spec);
  }

  switch (config.stateManagement) {
    case StateManagementOption.none:
      break;
    case StateManagementOption.provider:
      add(PackageVersions.provider);
    case StateManagementOption.riverpod:
      add(PackageVersions.flutterRiverpod);
    case StateManagementOption.riverpodGen:
      add(PackageVersions.flutterRiverpod);
      add(PackageVersions.riverpodAnnotation);
      add(PackageVersions.riverpodGenerator);
      add(PackageVersions.buildRunner);
    case StateManagementOption.bloc:
      add(PackageVersions.flutterBloc);
    case StateManagementOption.signals:
      add(PackageVersions.signalsFlutter);
  }

  switch (config.routing) {
    case RoutingOption.none:
      break;
    case RoutingOption.goRouter:
      add(PackageVersions.goRouter);
    case RoutingOption.goRouterTyped:
      add(PackageVersions.goRouter);
      add(PackageVersions.goRouterBuilder);
      add(PackageVersions.buildRunner);
    case RoutingOption.autoRoute:
      add(PackageVersions.autoRoute);
      add(PackageVersions.autoRouteGenerator);
      add(PackageVersions.buildRunner);
  }

  if (config.useFlexColorScheme) {
    add(PackageVersions.flexColorScheme);
  }
  if (config.useGoogleFonts) {
    add(PackageVersions.googleFonts);
  }
  if (config.createLocalStorageService) {
    add(PackageVersions.sharedPreferences);
  }
  if (config.createSecureStorageService) {
    add(PackageVersions.flutterSecureStorage);
  }
  if (config.useDrift) {
    add(PackageVersions.drift);
    add(PackageVersions.driftFlutter);
    add(PackageVersions.driftDev);
    add(PackageVersions.buildRunner);
  }
  if (config.initializeDotEnv) {
    add(PackageVersions.flutterDotEnv);
  }

  return specs;
}

/// Returns all bare package names (runtime and dev) selected by [config].
List<String> selectedPackageNames(Config config) => [
  for (final spec in selectedPackageSpecs(config)) spec.name,
];

/// Single source of truth describing everything that scaffolding a [Config]
/// will install, write, modify, and run.
class ScaffoldPlan {
  /// Pub-add specs for runtime `dependencies`.
  final List<String> runtimeDependencies;

  /// Pub-add specs for `dev_dependencies`.
  final List<String> devDependencies;

  /// Whether `dart run build_runner build --delete-conflicting-outputs` must
  /// run after generating files.
  final bool runsBuildRunner;

  /// Map of project-relative forward-slash paths to generated file contents.
  final Map<String, String> filesToWrite;

  /// Project-relative paths of existing files created by `flutter create` that
  /// will be patched.
  final List<String> filesToModify;

  /// Standard `lib/` directories created for every project.
  final List<String> standardDirectories;

  /// Subset of [standardDirectories] that receive no generated files in
  /// [filesToWrite] and therefore get a `.gitkeep` file.
  final List<String> emptyDirectoriesForGitkeep;

  /// Creates a [ScaffoldPlan].
  const ScaffoldPlan({
    required this.runtimeDependencies,
    required this.devDependencies,
    required this.runsBuildRunner,
    required this.filesToWrite,
    required this.filesToModify,
    required this.standardDirectories,
    required this.emptyDirectoriesForGitkeep,
  });
}

/// Builds the complete [ScaffoldPlan] for [config].
ScaffoldPlan buildScaffoldPlan(Config config) {
  final specs = selectedPackageSpecs(config);
  final runtimeDependencies = <String>[
    for (final spec in specs)
      if (!spec.isDev) spec.pubAddSpec,
  ];
  final devDependencies = <String>[
    for (final spec in specs)
      if (spec.isDev) spec.pubAddSpec,
  ];

  final filesToWrite = <String, String>{
    'lib/main.dart': buildMainDart(config),
    'lib/home_page.dart': buildHomePageDart(config),
    'test/widget_test.dart': buildWidgetTestDart(config),
    'lib/constants/colors.dart': Templates.colorsContent,
    'lib/constants/assets.dart': Templates.assetsContent,
  };

  if (config.useFlexColorScheme || config.useGoogleFonts) {
    filesToWrite['lib/constants/theme.dart'] = buildThemeDart(config);
  }

  switch (config.stateManagement) {
    case StateManagementOption.none:
      break;
    case StateManagementOption.provider:
      filesToWrite['lib/providers/counter_provider.dart'] =
          StateManagementTemplates.counterProviderContent;
    case StateManagementOption.riverpod:
      filesToWrite['lib/providers/counter_notifier.dart'] =
          StateManagementTemplates.counterNotifierContent;
    case StateManagementOption.riverpodGen:
      filesToWrite['lib/providers/counter_notifier.dart'] =
          StateManagementTemplates.counterNotifierGenContent;
    case StateManagementOption.bloc:
      filesToWrite['lib/cubits/counter_cubit.dart'] =
          StateManagementTemplates.counterCubitContent;
    case StateManagementOption.signals:
      filesToWrite['lib/signals/counter_signal.dart'] =
          StateManagementTemplates.counterSignalContent;
  }

  switch (config.routing) {
    case RoutingOption.none:
      break;
    case RoutingOption.goRouter:
      filesToWrite['lib/router/router.dart'] = Templates.goRouterContent;
      filesToWrite['lib/router/routes.dart'] = Templates.routeNames;
    case RoutingOption.goRouterTyped:
      filesToWrite['lib/router/router.dart'] = Templates.goRouterTypedContent;
      filesToWrite['lib/router/routes.dart'] =
          Templates.goRouterTypedRoutesContent;
    case RoutingOption.autoRoute:
      filesToWrite['lib/router/router.dart'] = Templates.autoRouterContent;
  }

  if (config.initializeSizeUtils) {
    filesToWrite['lib/utils/size_utils.dart'] = Templates.sizeUtilsContent;
  }

  if (config.createLocalStorageService) {
    filesToWrite['lib/services/local_storage_service.dart'] =
        Templates.localStorageServiceContent;
  }

  if (config.createSecureStorageService) {
    filesToWrite['lib/services/secure_storage_service.dart'] =
        Templates.secureStorageServiceContent;
  }

  if (config.useDrift) {
    filesToWrite['lib/database/app_database.dart'] = buildAppDatabaseDart(
      config,
    );
  }

  final filesToModify = <String>[];
  if (config.initializeDotEnv) {
    filesToWrite['.env'] = Templates.dotEnvContent;
    filesToWrite['.env.example'] = Templates.dotEnvExampleContent;
    filesToModify.addAll(['pubspec.yaml', '.gitignore']);
  }

  final populatedDirs = <String>{};
  for (final path in filesToWrite.keys) {
    var slash = path.indexOf('/');
    while (slash != -1) {
      populatedDirs.add(path.substring(0, slash));
      slash = path.indexOf('/', slash + 1);
    }
  }
  final emptyDirectoriesForGitkeep = <String>[
    for (final dir in standardProjectDirectories)
      if (!populatedDirs.contains(dir)) dir,
  ];

  final runsBuildRunner =
      config.routing == RoutingOption.autoRoute ||
      config.routing == RoutingOption.goRouterTyped ||
      config.stateManagement == StateManagementOption.riverpodGen ||
      config.useDrift;

  return ScaffoldPlan(
    runtimeDependencies: runtimeDependencies,
    devDependencies: devDependencies,
    runsBuildRunner: runsBuildRunner,
    filesToWrite: filesToWrite,
    filesToModify: filesToModify,
    standardDirectories: standardProjectDirectories,
    emptyDirectoriesForGitkeep: emptyDirectoriesForGitkeep,
  );
}
