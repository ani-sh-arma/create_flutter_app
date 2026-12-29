import 'package:create_flutter_app/config.dart';

/// Builds the generated `lib/main.dart` source file for [config].
String buildMainDart(Config config) {
  final packageImports = <String>['package:flutter/material.dart'];
  final relativeImports = <String>[];

  if (config.initializeDotEnv) {
    packageImports.add('package:flutter_dotenv/flutter_dotenv.dart');
  }

  switch (config.stateManagement) {
    case StateManagementOption.none:
      break;
    case StateManagementOption.provider:
      packageImports.add('package:provider/provider.dart');
      relativeImports.add('providers/counter_provider.dart');
    case StateManagementOption.riverpod:
    case StateManagementOption.riverpodGen:
      packageImports.add('package:flutter_riverpod/flutter_riverpod.dart');
    case StateManagementOption.bloc:
      packageImports.add('package:flutter_bloc/flutter_bloc.dart');
      relativeImports.add('cubits/counter_cubit.dart');
    case StateManagementOption.signals:
      break;
  }

  switch (config.routing) {
    case RoutingOption.none:
      relativeImports.add('home_page.dart');
    case RoutingOption.goRouter:
    case RoutingOption.goRouterTyped:
    case RoutingOption.autoRoute:
      relativeImports.add('router/router.dart');
  }

  if (config.useFlexColorScheme || config.useGoogleFonts) {
    relativeImports.add('constants/theme.dart');
  }
  if (config.createLocalStorageService) {
    relativeImports.add('services/local_storage_service.dart');
  }
  if (config.initializeSizeUtils) {
    relativeImports.add('utils/size_utils.dart');
  }

  packageImports.sort();
  relativeImports.sort();

  final buffer = StringBuffer();

  for (final imp in packageImports) {
    buffer.writeln("import '$imp';");
  }
  if (relativeImports.isNotEmpty) {
    buffer.writeln();
    for (final imp in relativeImports) {
      buffer.writeln("import '$imp';");
    }
  }

  buffer.writeln();

  final needsAsync =
      config.initializeDotEnv || config.createLocalStorageService;
  if (needsAsync) {
    buffer.writeln('Future<void> main() async {');
    buffer.writeln('  WidgetsFlutterBinding.ensureInitialized();');
    if (config.createLocalStorageService) {
      buffer.writeln('  await LocalStorageService.init();');
    }
    if (config.initializeDotEnv) {
      buffer.writeln("  await dotenv.load(fileName: '.env');");
    }
    buffer.writeln('  runApp(const MyApp());');
    buffer.writeln('}');
  } else {
    buffer.writeln('void main() {');
    buffer.writeln('  runApp(const MyApp());');
    buffer.writeln('}');
  }

  buffer.writeln();
  buffer.writeln('class MyApp extends StatelessWidget {');
  buffer.writeln('  const MyApp({super.key});');
  buffer.writeln();
  buffer.writeln('  @override');
  buffer.writeln('  Widget build(BuildContext context) {');

  final hasWrapper =
      config.stateManagement != StateManagementOption.none &&
      config.stateManagement != StateManagementOption.signals;
  final appIndent = hasWrapper ? '      ' : '    ';
  final propIndent = '$appIndent  ';
  final materialApp = _buildMaterialApp(config, appIndent, propIndent);

  switch (config.stateManagement) {
    case StateManagementOption.none:
    case StateManagementOption.signals:
      buffer.writeln('    return $materialApp;');
    case StateManagementOption.provider:
      buffer.writeln('    return MultiProvider(');
      buffer.writeln('      providers: [');
      buffer.writeln(
        '        ChangeNotifierProvider(create: (_) => CounterProvider()),',
      );
      buffer.writeln('        // Add more providers here.');
      buffer.writeln('      ],');
      buffer.writeln('      child: $materialApp,');
      buffer.writeln('    );');
    case StateManagementOption.riverpod:
    case StateManagementOption.riverpodGen:
      buffer.writeln('    return ProviderScope(');
      buffer.writeln('      child: $materialApp,');
      buffer.writeln('    );');
    case StateManagementOption.bloc:
      buffer.writeln('    return MultiBlocProvider(');
      buffer.writeln('      providers: [');
      buffer.writeln('        BlocProvider(create: (_) => CounterCubit()),');
      buffer.writeln('        // Add more blocs here.');
      buffer.writeln('      ],');
      buffer.writeln('      child: $materialApp,');
      buffer.writeln('    );');
  }

  buffer.writeln('  }');
  buffer.writeln('}');

  return buffer.toString();
}

String _buildMaterialApp(Config config, String appIndent, String propIndent) {
  final constructor =
      config.routing == RoutingOption.none
          ? 'MaterialApp'
          : 'MaterialApp.router';
  final lines = <String>[
    '$constructor(',
    "${propIndent}title: '${config.projectName}',",
  ];

  if (config.useFlexColorScheme || config.useGoogleFonts) {
    lines.add('${propIndent}theme: AppTheme.light,');
    lines.add('${propIndent}darkTheme: AppTheme.dark,');
  }

  switch (config.routing) {
    case RoutingOption.none:
      lines.add('${propIndent}home: const HomePage(),');
    case RoutingOption.goRouter:
    case RoutingOption.goRouterTyped:
      lines.add('${propIndent}routerConfig: appRouter,');
    case RoutingOption.autoRoute:
      lines.add('${propIndent}routerConfig: appRouter.config(),');
  }

  if (config.initializeSizeUtils) {
    lines.add('${propIndent}builder: (context, child) {');
    lines.add('$propIndent  SizeUtils.init(context);');
    lines.add('$propIndent  return child ?? const SizedBox.shrink();');
    lines.add('$propIndent},');
  }

  lines.add('$appIndent)');
  return lines.join('\n');
}
