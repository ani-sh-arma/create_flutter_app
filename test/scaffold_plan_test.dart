import 'package:create_flutter_app/config.dart';
import 'package:create_flutter_app/src/scaffold_plan.dart';
import 'package:test/test.dart';

void main() {
  Config makeConfig({
    String projectName = 'my_app',
    StateManagementOption state = StateManagementOption.none,
    RoutingOption routing = RoutingOption.none,
    bool flex = false,
    bool storage = false,
    bool sizeUtils = false,
    bool dotEnv = false,
  }) {
    return Config(
      projectName: projectName,
      stateManagement: state,
      routing: routing,
      useFlexColorScheme: flex,
      createLocalStorageService: storage,
      initializeSizeUtils: sizeUtils,
      initializeDotEnv: dotEnv,
    );
  }

  group('PackageVersions & ScaffoldPlan', () {
    test(
      'pins flex_color_scheme, provider, shared_preferences, and build_runner',
      () {
        final config = makeConfig(
          state: StateManagementOption.provider,
          routing: RoutingOption.autoRoute,
          flex: true,
          storage: true,
          dotEnv: true,
        );
        final plan = buildScaffoldPlan(config);

        expect(
          plan.runtimeDependencies,
          equals([
            'provider:^6.1.0',
            'auto_route',
            'flex_color_scheme:^8.2.0',
            'shared_preferences:^2.3.0',
            'flutter_dotenv',
          ]),
        );
        expect(
          plan.devDependencies,
          equals(['auto_route_generator', 'build_runner:^2.4.0']),
        );
        expect(plan.runsBuildRunner, isTrue);
        expect(
          selectedPackageNames(config),
          equals([
            'provider',
            'auto_route',
            'auto_route_generator',
            'build_runner',
            'flex_color_scheme',
            'shared_preferences',
            'flutter_dotenv',
          ]),
        );
      },
    );

    test(
      'places .gitkeep only in standard directories without generated files',
      () {
        final minimalPlan = buildScaffoldPlan(makeConfig());
        expect(
          minimalPlan.emptyDirectoriesForGitkeep,
          isNot(contains('lib/constants')),
        );
        expect(
          minimalPlan.emptyDirectoriesForGitkeep,
          containsAll([
            'lib/features',
            'lib/models',
            'lib/services',
            'lib/utils',
          ]),
        );
        expect(minimalPlan.runsBuildRunner, isFalse);
        expect(minimalPlan.filesToModify, isEmpty);

        final fullPlan = buildScaffoldPlan(
          makeConfig(storage: true, sizeUtils: true, dotEnv: true),
        );
        expect(
          fullPlan.emptyDirectoriesForGitkeep,
          equals(['lib/features', 'lib/models']),
        );
        expect(fullPlan.filesToModify, equals(['pubspec.yaml', '.gitignore']));
        expect(
          fullPlan.filesToWrite.keys,
          containsAll(['.env', '.env.example']),
        );
      },
    );
  });

  group('template generation matrix', () {
    test('generates valid placeholder-free files across all combinations', () {
      final featureFlags =
          <(bool flex, bool storage, bool sizeUtils, bool dotEnv)>[
            (false, false, false, false),
            (true, false, false, false),
            (false, true, false, false),
            (false, false, true, false),
            (false, false, false, true),
            (true, true, true, true),
          ];

      for (final state in StateManagementOption.values) {
        for (final routing in RoutingOption.values) {
          for (final (flex, storage, sizeUtils, dotEnv) in featureFlags) {
            final config = makeConfig(
              projectName: 'alpha_app',
              state: state,
              routing: routing,
              flex: flex,
              storage: storage,
              sizeUtils: sizeUtils,
              dotEnv: dotEnv,
            );
            final plan = buildScaffoldPlan(config);

            for (final entry in plan.filesToWrite.entries) {
              expect(
                entry.value,
                isNot(contains('{{')),
                reason:
                    'Found unresolved opening placeholder in ${entry.key} for $config',
              );
              expect(
                entry.value,
                isNot(contains('}}')),
                reason:
                    'Found unresolved closing placeholder in ${entry.key} for $config',
              );
            }

            final mainDart = plan.filesToWrite['lib/main.dart']!;
            final homeDart = plan.filesToWrite['lib/home_page.dart']!;
            final testDart = plan.filesToWrite['test/widget_test.dart']!;

            // const MyApp() everywhere.
            expect(mainDart, contains('runApp(const MyApp());'));

            // Async main only when dotenv or localStorage is enabled.
            final expectsAsync = dotEnv || storage;
            if (expectsAsync) {
              expect(mainDart, contains('Future<void> main() async {'));
              expect(
                mainDart,
                contains('WidgetsFlutterBinding.ensureInitialized();'),
              );
            } else {
              expect(mainDart, contains('void main() {'));
              expect(mainDart, isNot(contains('WidgetsFlutterBinding')));
            }

            // Routing wiring.
            switch (routing) {
              case RoutingOption.none:
                expect(mainDart, contains('MaterialApp('));
                expect(mainDart, contains('home: const HomePage(),'));
                expect(homeDart, isNot(contains('@RoutePage()')));
              case RoutingOption.goRouter:
                expect(mainDart, contains('MaterialApp.router('));
                expect(mainDart, contains('routerConfig: appRouter,'));
                expect(homeDart, isNot(contains('@RoutePage()')));
              case RoutingOption.autoRoute:
                expect(mainDart, contains('MaterialApp.router('));
                expect(mainDart, contains('routerConfig: appRouter.config(),'));
                expect(
                  homeDart,
                  contains("import 'package:auto_route/auto_route.dart';"),
                );
                expect(homeDart, contains('@RoutePage()'));
                final routerDart = plan.filesToWrite['lib/router/router.dart']!;
                expect(
                  routerDart,
                  contains(
                    'dart run build_runner build --delete-conflicting-outputs',
                  ),
                );
                expect(routerDart, contains('AppRouter createAppRouter()'));
                expect(
                  routerDart,
                  contains('final appRouter = createAppRouter();'),
                );
            }
            if (routing == RoutingOption.goRouter) {
              final routerDart = plan.filesToWrite['lib/router/router.dart']!;
              expect(routerDart, contains('GoRouter createAppRouter()'));
              expect(
                routerDart,
                contains('final appRouter = createAppRouter();'),
              );
            }

            // State management preserved even when combined with autoRoute.
            switch (state) {
              case StateManagementOption.none:
                expect(
                  homeDart,
                  contains("Text('Welcome! Start building your app here.')"),
                );
                expect(
                  testDart,
                  contains(
                    "expect(find.text('Welcome! Start building your app here.'), findsOneWidget);",
                  ),
                );
                expect(
                  testDart,
                  isNot(contains('package:flutter/material.dart')),
                );
              case StateManagementOption.provider:
                expect(mainDart, contains('MultiProvider('));
                expect(homeDart, contains('Consumer<CounterProvider>'));
                expect(
                  plan.filesToWrite['lib/providers/counter_provider.dart'],
                  contains("import 'package:flutter/foundation.dart';"),
                );
                expect(
                  plan.filesToWrite['lib/providers/counter_provider.dart'],
                  isNot(contains('material.dart')),
                );
              case StateManagementOption.riverpod:
                expect(mainDart, contains('ProviderScope('));
                expect(
                  homeDart,
                  contains('class HomePage extends ConsumerWidget'),
                );
                expect(
                  plan.filesToWrite['lib/providers/counter_notifier.dart'],
                  isNot(contains('StateProvider')),
                );
              case StateManagementOption.bloc:
                expect(mainDart, contains('MultiBlocProvider('));
                expect(homeDart, contains('BlocBuilder<CounterCubit, int>'));
            }

            if (state != StateManagementOption.none) {
              expect(
                testDart,
                contains("import 'package:flutter/material.dart';"),
              );
              expect(
                testDart,
                contains("expect(find.text('Count: 0'), findsOneWidget);"),
              );
              expect(
                testDart,
                contains('await tester.tap(find.byIcon(Icons.add));'),
              );
              expect(
                testDart,
                contains("expect(find.text('Count: 1'), findsOneWidget);"),
              );
            }

            // Package imports in widget_test.dart are sorted even for `alpha_app`.
            final testImports =
                testDart
                    .split('\n')
                    .where((l) => l.startsWith('import '))
                    .toList();
            expect(testImports, equals([...testImports]..sort()));

            // Theme.
            if (flex) {
              expect(mainDart, contains('theme: AppTheme.light,'));
              expect(mainDart, contains('darkTheme: AppTheme.dark,'));
              final themeDart = plan.filesToWrite['lib/constants/theme.dart']!;
              expect(themeDart, contains('static final ThemeData light'));
              expect(themeDart, contains('static final ThemeData dark'));
            }

            // SizeUtils.
            if (sizeUtils) {
              expect(mainDart, contains('SizeUtils.init(context);'));
              final sizeDart = plan.filesToWrite['lib/utils/size_utils.dart']!;
              expect(sizeDart, contains('MediaQuery.sizeOf(context)'));
              expect(sizeDart, contains('static bool _initialized = false;'));
              expect(
                sizeDart,
                contains('static bool get isInitialized => _initialized;'),
              );
              expect(
                sizeDart,
                contains('static double width(double designWidth)'),
              );
              expect(
                sizeDart,
                contains('static double height(double designHeight)'),
              );
              expect(sizeDart, contains('static bool isTablet = false;'));
              expect(sizeDart, contains('static bool isDesktop = false;'));
              expect(sizeDart, contains('static void resetForTesting()'));
            }

            // LocalStorageService.
            if (storage) {
              final storageDart =
                  plan.filesToWrite['lib/services/local_storage_service.dart']!;
              expect(
                storageDart,
                contains('static SharedPreferences? _prefs;'),
              );
              expect(
                storageDart,
                contains('static void initWith(SharedPreferences prefs)'),
              );
              expect(storageDart, contains('static void resetForTesting()'));
              expect(
                storageDart,
                contains(
                  'LocalStorageService.init() must be called before use.',
                ),
              );
              expect(
                storageDart,
                contains('static bool containsKey(String key)'),
              );
              expect(storageDart, contains('setStringList'));
              expect(storageDart, contains('getStringList'));
            }

            // DotEnv.
            if (dotEnv) {
              final envContent = plan.filesToWrite['.env']!;
              expect(envContent, contains('APP_ENV=development'));
              expect(envContent, contains('plaintext'));
              expect(
                plan.filesToWrite['.env.example'],
                contains('APP_ENV=development'),
              );
            }
          }
        }
      }
    });
  });
}
