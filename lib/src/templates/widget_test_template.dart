import 'package:create_flutter_app/config.dart';

/// Builds a passing `test/widget_test.dart` matching [config].
String buildWidgetTestDart(Config config) {
  final isCounter = config.stateManagement != StateManagementOption.none;
  final isSignals = config.stateManagement == StateManagementOption.signals;
  final imports = <String>[
    if (isCounter) 'package:flutter/material.dart',
    'package:flutter_test/flutter_test.dart',
    if (config.useGoogleFonts) 'package:google_fonts/google_fonts.dart',
    'package:${config.projectName}/main.dart',
    if (isSignals) 'package:${config.projectName}/signals/counter_signal.dart',
  ]..sort();

  final buffer = StringBuffer();
  for (final imp in imports) {
    buffer.writeln("import '$imp';");
  }
  buffer.writeln();
  buffer.writeln('void main() {');

  if (config.useGoogleFonts) {
    buffer.writeln('  setUpAll(() {');
    buffer.writeln('    GoogleFonts.config.allowRuntimeFetching = false;');
    buffer.writeln('  });');
    buffer.writeln();
  }

  if (isSignals) {
    buffer.writeln('  setUp(resetCounter);');
    buffer.writeln();
  }

  if (isCounter) {
    buffer.writeln(
      "  testWidgets('counter increments smoke test', (WidgetTester tester) async {",
    );
    buffer.writeln('    await tester.pumpWidget(const MyApp());');
    buffer.writeln('    await tester.pumpAndSettle();');
    buffer.writeln();
    buffer.writeln("    expect(find.text('Count: 0'), findsOneWidget);");
    buffer.writeln();
    buffer.writeln('    await tester.tap(find.byIcon(Icons.add));');
    buffer.writeln('    await tester.pump();');
    buffer.writeln();
    buffer.writeln("    expect(find.text('Count: 1'), findsOneWidget);");
    buffer.writeln('  });');
  } else {
    buffer.writeln(
      "  testWidgets('renders home page', (WidgetTester tester) async {",
    );
    buffer.writeln('    await tester.pumpWidget(const MyApp());');
    buffer.writeln('    await tester.pumpAndSettle();');
    buffer.writeln();
    buffer.writeln(
      "    expect(find.text('Welcome! Start building your app here.'), findsOneWidget);",
    );
    buffer.writeln('  });');
  }

  buffer.writeln('}');
  return buffer.toString();
}
