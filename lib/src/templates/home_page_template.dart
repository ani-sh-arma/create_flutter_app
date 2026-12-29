import 'package:create_flutter_app/config.dart';

/// Builds the generated `lib/home_page.dart` source file for [config].
///
/// Composes the selected [Config.stateManagement] UI with `@RoutePage()` when
/// [Config.routing] is [RoutingOption.autoRoute], so routing and state
/// management never overwrite each other.
String buildHomePageDart(Config config) {
  final packageImports = <String>['package:flutter/material.dart'];
  final relativeImports = <String>[];

  if (config.routing == RoutingOption.autoRoute) {
    packageImports.add('package:auto_route/auto_route.dart');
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
      relativeImports.add('providers/counter_notifier.dart');
    case StateManagementOption.bloc:
      packageImports.add('package:flutter_bloc/flutter_bloc.dart');
      relativeImports.add('cubits/counter_cubit.dart');
    case StateManagementOption.signals:
      packageImports.add('package:signals_flutter/signals_flutter.dart');
      relativeImports.add('signals/counter_signal.dart');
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

  if (config.routing == RoutingOption.autoRoute) {
    buffer.writeln('@RoutePage()');
  }

  switch (config.stateManagement) {
    case StateManagementOption.none:
      buffer.write(_noneBody);
    case StateManagementOption.provider:
      buffer.write(_providerBody);
    case StateManagementOption.riverpod:
    case StateManagementOption.riverpodGen:
      buffer.write(_riverpodBody);
    case StateManagementOption.bloc:
      buffer.write(_blocBody);
    case StateManagementOption.signals:
      buffer.write(_signalsBody);
  }

  return buffer.toString();
}

const String _noneBody = '''
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
      ),
      body: const Center(
        child: Text('Welcome! Start building your app here.'),
      ),
    );
  }
}
''';

const String _providerBody = '''
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Counter'),
      ),
      body: Center(
        child: Consumer<CounterProvider>(
          builder: (context, counterProvider, child) {
            return Text(
              'Count: \${counterProvider.counter}',
              style: Theme.of(context).textTheme.headlineMedium,
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<CounterProvider>().increment(),
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
''';

const String _riverpodBody = '''
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counter = ref.watch(counterProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Counter'),
      ),
      body: Center(
        child: Text(
          'Count: \$counter',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => ref.read(counterProvider.notifier).increment(),
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
''';

const String _blocBody = '''
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Counter'),
      ),
      body: Center(
        child: BlocBuilder<CounterCubit, int>(
          builder: (context, state) {
            return Text(
              'Count: \$state',
              style: Theme.of(context).textTheme.headlineMedium,
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<CounterCubit>().increment(),
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
''';

const String _signalsBody = '''
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Counter'),
      ),
      body: Center(
        child: SignalBuilder(
          builder:
              (context) => Text(
                'Count: \${counterSignal.value}',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
''';
