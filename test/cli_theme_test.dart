import 'package:create_flutter_app/create_flutter_app.dart';
import 'package:test/test.dart';

void main() {
  group('stripAnsi and visibleLength', () {
    test('strips ANSI SGR sequences and measures visible rune length', () {
      const styled =
          '\x1B[1;96m✦ create_flutter_app\x1B[0m  \x1B[90mv1.3.0\x1B[0m';
      expect(stripAnsi(styled), equals('✦ create_flutter_app  v1.3.0'));
      expect(
        visibleLength(styled),
        equals('✦ create_flutter_app  v1.3.0'.length),
      );
      expect(stripAnsi('plain text'), equals('plain text'));
      expect(visibleLength('plain text'), equals(10));
      expect(visibleLength(''), equals(0));
    });
  });

  group('CliTheme styling helpers', () {
    test('returns plain text when useColor is false', () {
      const theme = CliTheme(useColor: false);
      expect(theme.brand('hi'), equals('hi'));
      expect(theme.accent('hi'), equals('hi'));
      expect(theme.bold('hi'), equals('hi'));
      expect(theme.dim('hi'), equals('hi'));
      expect(theme.success('hi'), equals('hi'));
      expect(theme.warning('hi'), equals('hi'));
      expect(theme.error('hi'), equals('hi'));
      expect(theme.badgeEnabled('Enabled'), equals('● Enabled'));
      expect(theme.badgeDisabled('Off'), equals('○ Off'));
    });

    test('wraps with expected ANSI codes when useColor is true', () {
      const theme = CliTheme(useColor: true);
      expect(theme.brand('x'), equals('\x1B[1;96mx\x1B[0m'));
      expect(theme.accent('x'), equals('\x1B[36mx\x1B[0m'));
      expect(theme.bold('x'), equals('\x1B[1mx\x1B[0m'));
      expect(theme.dim('x'), equals('\x1B[90mx\x1B[0m'));
      expect(theme.success('x'), equals('\x1B[32mx\x1B[0m'));
      expect(theme.warning('x'), equals('\x1B[33mx\x1B[0m'));
      expect(theme.error('x'), equals('\x1B[1;31mx\x1B[0m'));
      expect(theme.badgeEnabled('Enabled'), equals('\x1B[32m● Enabled\x1B[0m'));
      expect(theme.badgeDisabled('Off'), equals('\x1B[90m○ Off\x1B[0m'));
    });
  });

  group('renderBanner', () {
    for (final useColor in const [false, true]) {
      test('renders aligned rounded banner (useColor=$useColor)', () {
        final theme = CliTheme(useColor: useColor);
        final banner = theme.renderBanner('1.3.0');
        final lines = banner.split('\n');

        expect(lines.length, equals(4));
        if (!useColor) {
          expect(banner, isNot(contains('\x1B[')));
        } else {
          expect(banner, contains('\x1B[1;96m✦ create_flutter_app\x1B[0m'));
        }

        final widths = lines.map(visibleLength).toSet();
        expect(widths, hasLength(1), reason: 'All banner lines must match');
        expect(widths.single, greaterThanOrEqualTo(48));

        final plainLines = lines.map(stripAnsi).toList();
        expect(plainLines.first, startsWith('╭'));
        expect(plainLines.first, endsWith('╮'));
        expect(plainLines.last, startsWith('╰'));
        expect(plainLines.last, endsWith('╯'));
        expect(plainLines[1], contains('✦ create_flutter_app  v1.3.0'));
        expect(
          plainLines[2],
          contains('Scaffold modern Flutter apps in seconds'),
        );
      });
    }
  });

  group('renderBox', () {
    test(
      'keeps identical visible width across ANSI-styled lines and title',
      () {
        const theme = CliTheme(useColor: true);
        final box = theme.renderBox(
          title: 'Configuration',
          lines: theme.renderKeyValueRows([
            ('Name', theme.bold('my_app')),
            ('State', theme.accent('riverpodGen')),
            ('Drift', theme.badgeEnabled('Enabled')),
            ('DotEnv', theme.badgeDisabled('Off')),
            ('Long', 'a' * 60),
          ]),
        );

        final lines = box.split('\n');
        final widths = lines.map(visibleLength).toSet();
        expect(widths, hasLength(1));

        final plainLines = lines.map(stripAnsi).toList();
        expect(plainLines.first, startsWith('╭─ Configuration '));
        expect(plainLines.first, endsWith('╮'));
        for (var i = 1; i < plainLines.length - 1; i++) {
          expect(plainLines[i], startsWith('│  '));
          expect(plainLines[i], endsWith('  │'));
        }
        expect(plainLines.last, startsWith('╰'));
        expect(plainLines.last, endsWith('╯'));
      },
    );

    test('expands box when title exceeds minWidth and content', () {
      const theme = CliTheme(useColor: false);
      const longTitle =
          'A Very Long Section Title That Exceeds Minimum Box Width';
      final box = theme.renderBox(
        title: longTitle,
        lines: const ['short'],
        minWidth: 20,
      );
      final lines = box.split('\n');
      expect(lines.map(visibleLength).toSet(), hasLength(1));
      expect(lines.first, contains(longTitle));
      expect(lines.first, endsWith('╮'));
      expect(lines.last, endsWith('╯'));
    });
  });

  group('renderKeyValueRows', () {
    test('returns empty list for empty input', () {
      const theme = CliTheme(useColor: false);
      expect(theme.renderKeyValueRows(const []), isEmpty);
    });

    test('pads labels to the widest visible label', () {
      const theme = CliTheme(useColor: false);
      final rows = theme.renderKeyValueRows(const [
        ('A', 'one'),
        ('Longer', 'two'),
        ('Mid', 'three'),
      ]);
      expect(
        rows,
        equals(const ['A     : one', 'Longer: two', 'Mid   : three']),
      );
    });

    test('handles ANSI-styled labels using visibleLength', () {
      const theme = CliTheme(useColor: true);
      final rows = theme.renderKeyValueRows([
        (theme.bold('A'), '1'),
        (theme.accent('Long'), '2'),
      ]);
      expect(stripAnsi(rows[0]), equals('A   : 1'));
      expect(stripAnsi(rows[1]), equals('Long: 2'));
    });
  });

  group('StdPromptIO vertical-rail UX', () {
    test('defaults useColor to false when custom out buffer is passed', () {
      final out = StringBuffer();
      final err = StringBuffer();
      final inputs = ['bad name', 'good_name', '1', 'y'];
      var idx = 0;
      final io = StdPromptIO(
        readLine: () => inputs[idx++],
        out: out,
        err: err,
        isInteractive: true,
      );

      expect(
        io.askText(
          'Project Name',
          defaultValue: 'my_project',
          validate: validateProjectName,
        ),
        equals('good_name'),
      );
      expect(
        io.askChoice(
          'Choose state:',
          StateManagementOption.values,
          label: (o) => o.name,
          description: (o) => 'desc for ${o.name}',
          defaultValue: StateManagementOption.none,
        ),
        equals(StateManagementOption.none),
      );
      expect(io.askBool('Use theming?', defaultValue: false), isTrue);

      expect(out.toString(), isNot(contains('\x1B[')));
      expect(err.toString(), isNot(contains('\x1B[')));
      expect(out.toString(), contains('◆  Project Name [my_project]: '));
      expect(out.toString(), contains('│  ✓ good_name'));
      expect(out.toString(), contains('— desc for none'));
      expect(out.toString(), contains('— desc for riverpodGen'));
      expect(out.toString(), contains('└  Choose [1-6] (1): '));
      expect(out.toString(), contains('│  ✓ Yes'));
      expect(err.toString(), contains('│  ✗ '));
    });

    test(
      'emits ANSI colors and aligned descriptions when useColor is true',
      () {
        final out = StringBuffer();
        final err = StringBuffer();
        final inputs = ['invalid', '2', 'n'];
        var idx = 0;
        final io = StdPromptIO(
          readLine: () => inputs[idx++],
          out: out,
          err: err,
          isInteractive: true,
          useColor: true,
        );

        final picked = io.askChoice(
          'Choose routing:',
          RoutingOption.values,
          label: (o) => o.name,
          description:
              (o) => switch (o) {
                RoutingOption.none => 'Built-in Navigator 1.0',
                RoutingOption.goRouter => 'Declarative routing',
                RoutingOption.goRouterTyped => 'Typed routes',
                RoutingOption.autoRoute => 'Annotated routes',
              },
          defaultValue: RoutingOption.none,
        );
        expect(picked, equals(RoutingOption.goRouter));
        expect(io.askBool('Enable dotenv?'), isFalse);

        expect(out.toString(), contains('\x1B['));
        expect(err.toString(), contains('\x1B[1;31m✗ Invalid choice'));

        final plainLines =
            stripAnsi(
              out.toString(),
            ).split('\n').where((line) => line.contains(' — ')).toList();
        expect(plainLines, hasLength(4));
        final dashColumns = plainLines.map((l) => l.indexOf(' — ')).toSet();
        expect(
          dashColumns,
          hasLength(1),
          reason: 'All option descriptions should start at the same column',
        );
      },
    );
  });
}
