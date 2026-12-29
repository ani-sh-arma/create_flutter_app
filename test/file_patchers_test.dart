import 'package:create_flutter_app/src/file_patchers.dart';
import 'package:test/test.dart';

void main() {
  group('addEnvAssetToPubspec', () {
    test(
      'adds active assets block when flutter create has commented assets',
      () {
        const input = '''
name: sample_app
description: A new Flutter project.

flutter:
  uses-material-design: true

  # To add assets to your application, add an assets section, like this:
  # assets:
  #   - images/a_dot_burr.jpeg
''';

        final updated = addEnvAssetToPubspec(input);
        expect(
          updated,
          contains(
            'flutter:\n'
            '  uses-material-design: true\n'
            '  assets:\n'
            '    - .env\n',
          ),
        );
        expect(addEnvAssetToPubspec(updated), equals(updated));
      },
    );

    test('inserts .env into existing active assets section', () {
      const input = '''
name: sample_app

flutter:
  uses-material-design: true
  assets:
    - assets/images/
''';

      final updated = addEnvAssetToPubspec(input);
      expect(
        updated,
        equals(
          'name: sample_app\n'
          '\n'
          'flutter:\n'
          '  uses-material-design: true\n'
          '  assets:\n'
          '    - .env\n'
          '    - assets/images/\n',
        ),
      );
      expect(addEnvAssetToPubspec(updated), equals(updated));
    });

    test('is idempotent when .env is already present (quoted or unquoted)', () {
      const unquoted = '''
flutter:
  assets:
    - assets/images/
    - .env
''';
      const quoted = '''
flutter:
  assets:
    - ".env" # local config
''';
      expect(addEnvAssetToPubspec(unquoted), equals(unquoted));
      expect(addEnvAssetToPubspec(quoted), equals(quoted));
    });

    test(
      'appends assets under flutter section when neither active nor commented exists',
      () {
        const input = '''
name: sample_app

flutter:
  generate: true
''';

        final updated = addEnvAssetToPubspec(input);
        expect(
          updated,
          equals(
            'name: sample_app\n'
            '\n'
            'flutter:\n'
            '  generate: true\n'
            '  assets:\n'
            '    - .env\n',
          ),
        );
      },
    );

    test('appends flutter section when missing completely', () {
      const input = 'name: sample_app\n';
      final updated = addEnvAssetToPubspec(input);
      expect(
        updated,
        equals(
          'name: sample_app\n'
          '\n'
          'flutter:\n'
          '  assets:\n'
          '    - .env\n',
        ),
      );
    });

    test('ignores commented assets outside flutter and preserves CRLF', () {
      const input =
          'name: sample_app\r\nflutter:\r\n  # assets:\r\n  #   - .env\r\n';
      final updated = addEnvAssetToPubspec(input);
      expect(
        updated,
        equals(
          'name: sample_app\r\n'
          'flutter:\r\n'
          '  assets:\r\n'
          '    - .env\r\n'
          '  # assets:\r\n'
          '  #   - .env\r\n',
        ),
      );
    });

    test('expands flow-style empty assets: [] into multi-line block', () {
      const input = '''
name: sample_app

flutter:
  uses-material-design: true
  assets: []
''';
      final updated = addEnvAssetToPubspec(input);
      expect(
        updated,
        equals(
          'name: sample_app\n'
          '\n'
          'flutter:\n'
          '  uses-material-design: true\n'
          '  assets:\n'
          '    - .env\n',
        ),
      );
      expect(addEnvAssetToPubspec(updated), equals(updated));
    });

    test('recognizes ./.env as already present', () {
      const unquoted = '''
flutter:
  assets:
    - ./.env
''';
      const quoted = '''
flutter:
  assets:
    - "./.env"
''';
      expect(addEnvAssetToPubspec(unquoted), equals(unquoted));
      expect(addEnvAssetToPubspec(quoted), equals(quoted));
    });

    test('handles tab indentation safely', () {
      const input = 'flutter:\n\tassets:\n\t\t- assets/images/\n';
      final updated = addEnvAssetToPubspec(input);
      expect(
        updated,
        equals('flutter:\n\tassets:\n\t\t- .env\n\t\t- assets/images/\n'),
      );
      expect(addEnvAssetToPubspec(updated), equals(updated));
    });
  });

  group('addEnvToGitignore', () {
    test('appends .env and *.env when missing', () {
      const input = 'build/\n.dart_tool/\n';
      final updated = addEnvToGitignore(input);
      expect(
        updated,
        equals(
          'build/\n'
          '.dart_tool/\n'
          '\n'
          '# Environment variables — never commit these.\n'
          '.env\n'
          '*.env\n',
        ),
      );
      expect(addEnvToGitignore(updated), equals(updated));
    });

    test('does not treat comments or .env.local as matching .env', () {
      const input = '# .env\n# *.env\n.env.local\n';
      final updated = addEnvToGitignore(input);
      expect(
        updated,
        equals(
          '# .env\n'
          '# *.env\n'
          '.env.local\n'
          '\n'
          '# Environment variables — never commit these.\n'
          '.env\n'
          '*.env\n',
        ),
      );
    });

    test('appends only the missing entry when one is already present', () {
      const input = '.env\n';
      final updated = addEnvToGitignore(input);
      expect(
        updated,
        equals(
          '.env\n'
          '\n'
          '# Environment variables — never commit these.\n'
          '*.env\n',
        ),
      );
      expect(addEnvToGitignore(updated), equals(updated));
    });

    test(
      'is idempotent when both entries exist with surrounding whitespace',
      () {
        const input = '  .env  \n*.env\n';
        expect(addEnvToGitignore(input), equals(input));
      },
    );

    test('recognizes /.env, **/.env, and .env* as covering .env', () {
      for (final pattern in ['/.env', '**/.env', '.env*']) {
        final input = '$pattern\n*.env\n';
        expect(addEnvToGitignore(input), equals(input));
      }
    });

    test('re-adds .env when a later negation rule re-includes it', () {
      const negated = '.env\n*.env\n!.env\n';
      final updated = addEnvToGitignore(negated);
      expect(
        updated,
        equals(
          '.env\n'
          '*.env\n'
          '!.env\n'
          '\n'
          '# Environment variables — never commit these.\n'
          '.env\n',
        ),
      );

      const reIgnored = '!.env\n.env\n*.env\n';
      expect(addEnvToGitignore(reIgnored), equals(reIgnored));

      const negatedAnchored = '/.env\n*.env\n!/.env\n';
      expect(addEnvToGitignore(negatedAnchored), contains('\n.env\n'));
    });
  });
}
