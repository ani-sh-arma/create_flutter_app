import 'dart:io';

import 'package:create_flutter_app/create_flutter_app.dart';
import 'package:test/test.dart';

StdPromptIO _makePromptIO(
  List<String?> inputs, {
  StringBuffer? out,
  StringBuffer? err,
  bool isInteractive = true,
}) {
  var index = 0;
  return StdPromptIO(
    readLine: () {
      if (index >= inputs.length) return null;
      return inputs[index++];
    },
    out: out ?? StringBuffer(),
    err: err ?? StringBuffer(),
    isInteractive: isInteractive,
  );
}

void main() {
  // ---------------------------------------------------------------------------
  // validateProjectName tests
  // ---------------------------------------------------------------------------
  group('validateProjectName', () {
    test('accepts valid snake_case names', () {
      expect(validateProjectName('my_project'), isNull);
      expect(validateProjectName('hello'), isNull);
      expect(validateProjectName('app123'), isNull);
      expect(validateProjectName('my_cool_app_2'), isNull);
    });

    test('accepts non-keyword identifiers removed from _dartKeywords', () {
      expect(validateProjectName('function'), isNull);
      expect(validateProjectName('type'), isNull);
      expect(validateProjectName('when'), isNull);
      expect(validateProjectName('of'), isNull);
    });

    test('rejects empty string', () {
      expect(validateProjectName(''), isNotNull);
    });

    test('rejects names with spaces', () {
      expect(validateProjectName('my project'), isNotNull);
    });

    test('rejects names with dashes', () {
      expect(validateProjectName('my-project'), isNotNull);
    });

    test('rejects names with uppercase letters', () {
      expect(validateProjectName('MyProject'), isNotNull);
      expect(validateProjectName('myProject'), isNotNull);
    });

    test('rejects names starting with a digit', () {
      expect(validateProjectName('1project'), isNotNull);
      expect(validateProjectName('9lives'), isNotNull);
    });

    test('rejects names with special characters', () {
      expect(validateProjectName('my@project'), isNotNull);
      expect(validateProjectName('my.project'), isNotNull);
    });

    test('rejects reserved Dart keywords and forbidden package names', () {
      expect(validateProjectName('class'), isNotNull);
      expect(validateProjectName('import'), isNotNull);
      expect(validateProjectName('main'), isNotNull);
      expect(validateProjectName('abstract'), isNotNull);
      expect(validateProjectName('void'), isNotNull);
      expect(validateProjectName('flutter'), isNotNull);
      expect(validateProjectName('dart'), isNotNull);
    });

    test('rejects names longer than 64 characters', () {
      final longName = 'a' * 65;
      expect(validateProjectName(longName), isNotNull);
    });

    test('accepts names exactly 64 characters long', () {
      final maxName = 'a' * 64;
      expect(validateProjectName(maxName), isNull);
    });

    test('rejects Windows reserved device names', () {
      for (final name in [
        'con',
        'prn',
        'aux',
        'nul',
        'com1',
        'com9',
        'lpt1',
        'lpt9',
      ]) {
        expect(validateProjectName(name), contains('Windows'));
      }
    });
  });

  group('validatePlatforms', () {
    test('normalizes, trims, and deduplicates valid platforms', () {
      final result = validatePlatforms('Android, web , IOS, android');
      expect(result.error, isNull);
      expect(result.platforms, equals(['android', 'web', 'ios']));
    });

    test('rejects empty, empty-segment, and unknown platforms', () {
      expect(validatePlatforms('').error, isNotNull);
      expect(validatePlatforms('   ').error, isNotNull);
      expect(validatePlatforms('android,,ios').error, isNotNull);
      expect(validatePlatforms('android,fuchsia').error, contains('fuchsia'));
    });
  });

  group('validateProjectNameForDependencies', () {
    test('returns null when name does not collide', () {
      expect(
        validateProjectNameForDependencies('my_app', ['provider', 'go_router']),
        isNull,
      );
    });

    test('returns error message when name collides with dependency', () {
      final err = validateProjectNameForDependencies('provider', ['provider']);
      expect(err, isNotNull);
      expect(err, contains('provider'));
    });
  });

  // ---------------------------------------------------------------------------
  // validateOrg tests
  // ---------------------------------------------------------------------------
  group('validateOrg', () {
    test('accepts valid reverse-domain organizations', () {
      expect(validateOrg('com.example'), isNull);
      expect(validateOrg('io.my_org.mobile2'), isNull);
    });

    test('rejects invalid organizations', () {
      expect(validateOrg(''), isNotNull);
      expect(validateOrg('example'), isNotNull);
      expect(validateOrg('Com.Example'), isNotNull);
      expect(validateOrg('com.my app'), isNotNull);
      expect(validateOrg('com.123abc'), isNotNull);
      expect(validateOrg('.com.example'), isNotNull);
      expect(validateOrg('com.example.'), isNotNull);
      expect(validateOrg('com.my-org'), isNotNull);
    });
  });

  // ---------------------------------------------------------------------------
  // Config tests
  // ---------------------------------------------------------------------------
  group('Config', () {
    test('supports const construction and sensible defaults', () {
      const config = Config(
        projectName: 'my_app',
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      );
      expect(config.dryRun, isFalse);
      expect(config.useGoogleFonts, isFalse);
      expect(config.createSecureStorageService, isFalse);
      expect(config.useDrift, isFalse);
      expect(config.outputDirectory, isNull);
      expect(config.org, isNull);
      expect(config.platforms, isNull);
      expect(config.description, isNull);
      expect(config.verbose, isFalse);
      expect(config.quiet, isFalse);
      expect(config.noColor, isFalse);
      expect(config.projectPath, equals('my_app'));
    });

    test('compares platforms element-wise in == and hashCode', () {
      const a = Config(
        projectName: 'app',
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
        platforms: ['android', 'ios'],
        description: 'Demo',
        quiet: true,
        noColor: true,
      );
      final b = a.copyWith(platforms: ['android', 'ios']);
      expect(b, equals(a));
      expect(b.hashCode, equals(a.hashCode));

      final different = a.copyWith(platforms: ['android', 'web']);
      expect(different, isNot(equals(a)));

      final cleared = a.copyWith(platforms: null, description: null);
      expect(cleared.platforms, isNull);
      expect(cleared.description, isNull);
      expect(a.toString(), contains('Platforms: android, ios'));
      expect(a.toString(), contains('Description: Demo'));
      expect(a.toString(), contains('Quiet: Yes'));
      expect(a.toString(), contains('No Color: Yes'));
    });

    test('projectPath joins outputDirectory cleanly', () {
      final sep = Platform.pathSeparator;
      const base = Config(
        projectName: 'my_app',
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      );

      expect(
        base.copyWith(outputDirectory: '/tmp/projects').projectPath,
        equals('/tmp/projects${sep}my_app'),
      );
      expect(
        base.copyWith(outputDirectory: '/tmp/projects/').projectPath,
        equals('/tmp/projects${sep}my_app'),
      );
      expect(base.copyWith(outputDirectory: '').projectPath, equals('my_app'));
      expect(
        base.copyWith(outputDirectory: '/').projectPath,
        equals('/my_app'),
      );
    });

    test('copyWith, equality, and hashCode work for all fields', () {
      const a = Config(
        projectName: 'test_app',
        stateManagement: StateManagementOption.riverpod,
        routing: RoutingOption.goRouter,
        useFlexColorScheme: true,
        createLocalStorageService: false,
        initializeSizeUtils: true,
        initializeDotEnv: false,
        dryRun: true,
        outputDirectory: '/tmp/out',
        org: 'com.example',
        verbose: true,
      );
      final b = a.copyWith();
      expect(b, equals(a));
      expect(b.hashCode, equals(a.hashCode));

      final cleared = a.copyWith(outputDirectory: null, org: null);
      expect(cleared.outputDirectory, isNull);
      expect(cleared.org, isNull);
      expect(cleared, isNot(equals(a)));
    });

    test('toString includes all fields without leading indentation', () {
      const config = Config(
        projectName: 'test_app',
        stateManagement: StateManagementOption.riverpod,
        routing: RoutingOption.goRouter,
        useFlexColorScheme: true,
        createLocalStorageService: false,
        initializeSizeUtils: true,
        initializeDotEnv: false,
        dryRun: true,
        outputDirectory: '/tmp/out',
        org: 'com.example',
        verbose: true,
      );
      final str = config.toString();
      expect(str, startsWith('Project: test_app'));
      expect(str, contains('Output Directory: /tmp/out'));
      expect(str, contains('Organization: com.example'));
      expect(str, contains('riverpod'));
      expect(str, contains('goRouter'));
      expect(str, contains('Yes'));
      expect(str, contains('No'));
      expect(str, contains('Verbose: Yes'));
    });

    test('== returns false for every differing field', () {
      const base = Config(
        projectName: 'base_app',
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
        dryRun: false,
        outputDirectory: '/out',
        org: 'com.example',
        platforms: ['android', 'ios'],
        description: 'Base desc',
        verbose: false,
        quiet: false,
        noColor: false,
      );

      expect(base.copyWith(projectName: 'other_app'), isNot(equals(base)));
      expect(
        base.copyWith(stateManagement: StateManagementOption.bloc),
        isNot(equals(base)),
      );
      expect(
        base.copyWith(routing: RoutingOption.goRouter),
        isNot(equals(base)),
      );
      expect(base.copyWith(useFlexColorScheme: true), isNot(equals(base)));
      expect(base.copyWith(useGoogleFonts: true), isNot(equals(base)));
      expect(
        base.copyWith(createLocalStorageService: true),
        isNot(equals(base)),
      );
      expect(
        base.copyWith(createSecureStorageService: true),
        isNot(equals(base)),
      );
      expect(base.copyWith(useDrift: true), isNot(equals(base)));
      expect(base.copyWith(initializeSizeUtils: true), isNot(equals(base)));
      expect(base.copyWith(initializeDotEnv: true), isNot(equals(base)));
      expect(base.copyWith(dryRun: true), isNot(equals(base)));
      expect(base.copyWith(outputDirectory: '/other'), isNot(equals(base)));
      expect(base.copyWith(org: 'org.other'), isNot(equals(base)));
      expect(
        base.copyWith(platforms: ['android']),
        isNot(equals(base)),
      ); // length
      expect(
        base.copyWith(platforms: ['ios', 'android']),
        isNot(equals(base)),
      ); // order
      expect(base.copyWith(platforms: null), isNot(equals(base))); // null
      expect(base.copyWith(description: 'Other desc'), isNot(equals(base)));
      expect(base.copyWith(verbose: true), isNot(equals(base)));
      expect(base.copyWith(quiet: true), isNot(equals(base)));
      expect(base.copyWith(noColor: true), isNot(equals(base)));
    });

    test('toString omits absent optional fields', () {
      const minimal = Config(
        projectName: 'minimal_app',
        stateManagement: StateManagementOption.none,
        routing: RoutingOption.none,
        useFlexColorScheme: false,
        createLocalStorageService: false,
        initializeSizeUtils: false,
        initializeDotEnv: false,
      );
      final str = minimal.toString();
      expect(str, isNot(contains('Output Directory:')));
      expect(str, isNot(contains('Organization:')));
      expect(str, isNot(contains('Platforms:')));
      expect(str, isNot(contains('Description:')));
    });
  });

  // ---------------------------------------------------------------------------
  // StateManagementOption / RoutingOption enum tests
  // ---------------------------------------------------------------------------
  group('StateManagementOption', () {
    test('does not include getx', () {
      final names = StateManagementOption.values.map((e) => e.name).toList();
      expect(names, isNot(contains('getx')));
    });

    test('contains expected values', () {
      final names = StateManagementOption.values.map((e) => e.name).toList();
      expect(
        names,
        containsAll([
          'none',
          'provider',
          'riverpod',
          'riverpodGen',
          'bloc',
          'signals',
        ]),
      );
    });

    test('parse accepts canonical names and kebab/snake aliases', () {
      expect(
        StateManagementOption.parse('none'),
        equals(StateManagementOption.none),
      );
      expect(
        StateManagementOption.parse('NONE'),
        equals(StateManagementOption.none),
      );
      expect(
        StateManagementOption.parse('provider'),
        equals(StateManagementOption.provider),
      );
      expect(
        StateManagementOption.parse('riverpod'),
        equals(StateManagementOption.riverpod),
      );
      expect(
        StateManagementOption.parse('riverpodGen'),
        equals(StateManagementOption.riverpodGen),
      );
      expect(
        StateManagementOption.parse('riverpod-gen'),
        equals(StateManagementOption.riverpodGen),
      );
      expect(
        StateManagementOption.parse('riverpod_gen'),
        equals(StateManagementOption.riverpodGen),
      );
      expect(
        StateManagementOption.parse('RIVERPOD-GEN'),
        equals(StateManagementOption.riverpodGen),
      );
      expect(
        StateManagementOption.parse('bloc'),
        equals(StateManagementOption.bloc),
      );
      expect(
        StateManagementOption.parse('signals'),
        equals(StateManagementOption.signals),
      );
      expect(
        StateManagementOption.parse('SIGNALS'),
        equals(StateManagementOption.signals),
      );
      expect(
        () => StateManagementOption.parse('getx'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('RoutingOption', () {
    test('contains goRouter, goRouterTyped, and autoRoute', () {
      final names = RoutingOption.values.map((e) => e.name).toList();
      expect(
        names,
        containsAll(['none', 'goRouter', 'goRouterTyped', 'autoRoute']),
      );
    });

    test('parse accepts canonical names and kebab/snake aliases', () {
      expect(RoutingOption.parse('none'), equals(RoutingOption.none));
      expect(RoutingOption.parse('NONE'), equals(RoutingOption.none));
      expect(RoutingOption.parse('goRouter'), equals(RoutingOption.goRouter));
      expect(RoutingOption.parse('go-router'), equals(RoutingOption.goRouter));
      expect(RoutingOption.parse('go_router'), equals(RoutingOption.goRouter));
      expect(RoutingOption.parse('GO-ROUTER'), equals(RoutingOption.goRouter));
      expect(
        RoutingOption.parse('goRouterTyped'),
        equals(RoutingOption.goRouterTyped),
      );
      expect(
        RoutingOption.parse('go-router-typed'),
        equals(RoutingOption.goRouterTyped),
      );
      expect(
        RoutingOption.parse('go_router_typed'),
        equals(RoutingOption.goRouterTyped),
      );
      expect(
        RoutingOption.parse('GO-ROUTER-TYPED'),
        equals(RoutingOption.goRouterTyped),
      );
      expect(RoutingOption.parse('autoRoute'), equals(RoutingOption.autoRoute));
      expect(
        RoutingOption.parse('auto-route'),
        equals(RoutingOption.autoRoute),
      );
      expect(
        RoutingOption.parse('auto_route'),
        equals(RoutingOption.autoRoute),
      );
      expect(
        () => RoutingOption.parse('unknown'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // Logger tests
  // ---------------------------------------------------------------------------
  group('Logger', () {
    test('routes streams properly and gates debug on verbose', () {
      final out = StringBuffer();
      final err = StringBuffer();
      final logger = Logger(
        out: out,
        err: err,
        verbose: false,
        useColorOut: false,
        useColorErr: false,
      );

      logger.info('hello');
      logger.success('done');
      logger.warning('careful');
      logger.error('boom');
      logger.debug('hidden');

      expect(out.toString(), equals('[INFO] hello\n[✓] done\n'));
      expect(err.toString(), equals('[!] careful\n[✗] boom\n'));

      final verboseErr = StringBuffer();
      final verboseLogger = Logger(
        out: StringBuffer(),
        err: verboseErr,
        verbose: true,
        useColorOut: false,
        useColorErr: false,
      );
      verboseLogger.debug('visible');
      expect(verboseErr.toString(), equals('[DEBUG] visible\n'));
    });

    test('applies ANSI color overrides independently per stream', () {
      final out = StringBuffer();
      final err = StringBuffer();
      final logger = Logger(
        out: out,
        err: err,
        verbose: true,
        useColorOut: true,
        useColorErr: false,
      );

      logger.info('colored');
      logger.error('plain');

      expect(out.toString(), contains('\x1B[34m'));
      expect(err.toString(), isNot(contains('\x1B[')));
    });

    test(
      'quiet suppresses info/success/plain/debug but keeps warnings/errors',
      () {
        final out = StringBuffer();
        final err = StringBuffer();
        final logger = Logger(
          out: out,
          err: err,
          verbose: true,
          quiet: true,
          noColor: true,
        );

        logger.info('hidden');
        logger.success('hidden');
        logger.plain('hidden');
        logger.debug('hidden');
        logger.warning('shown warning');
        logger.error('shown error');

        expect(out.toString(), isEmpty);
        expect(err.toString(), equals('[!] shown warning\n[✗] shown error\n'));
      },
    );

    test(
      'noColor disables ANSI escapes even when stream overrides are true',
      () {
        final out = StringBuffer();
        final err = StringBuffer();
        final logger = Logger(
          out: out,
          err: err,
          noColor: true,
          useColorOut: true,
          useColorErr: true,
        );

        logger.info('plain');
        logger.error('plain');

        expect(out.toString(), isNot(contains('\x1B[')));
        expect(err.toString(), isNot(contains('\x1B[')));
      },
    );

    test(
      'plain() writes unstyled output even when ANSI colors are enabled',
      () {
        final out = StringBuffer();
        final logger = Logger(
          out: out,
          err: StringBuffer(),
          useColorOut: true,
          useColorErr: true,
        );
        logger.plain('plain line');
        expect(out.toString(), equals('plain line\n'));
        expect(out.toString(), isNot(contains('\x1B[')));
      },
    );

    test('top-level log helpers delegate to defaultLogger', () {
      final original = defaultLogger;
      addTearDown(() => defaultLogger = original);

      final out = StringBuffer();
      final err = StringBuffer();
      defaultLogger = Logger(
        out: out,
        err: err,
        verbose: true,
        useColorOut: false,
        useColorErr: false,
      );

      logInfo('i');
      logSuccess('s');
      logWarning('w');
      logError('e');
      logDebug('d');

      expect(out.toString(), equals('[INFO] i\n[✓] s\n'));
      expect(err.toString(), equals('[!] w\n[✗] e\n[DEBUG] d\n'));
    });
  });

  // ---------------------------------------------------------------------------
  // PromptIO tests
  // ---------------------------------------------------------------------------
  group('StdPromptIO', () {
    test('askText returns default, validates, and handles EOF', () {
      final err = StringBuffer();
      final io = _makePromptIO(['', 'Bad Name', 'valid_name'], err: err);

      expect(io.askText('Name', defaultValue: 'fallback'), equals('fallback'));
      expect(
        io.askText('Name', validate: validateProjectName),
        equals('valid_name'),
      );
      expect(err.toString(), isNotEmpty);

      final eofIo = _makePromptIO([null]);
      expect(
        () => eofIo.askText('Name'),
        throwsA(isA<UserCancelledException>()),
      );
    });

    test('askChoice accepts number, label, default, and handles EOF', () {
      final err = StringBuffer();
      final io = _makePromptIO(['invalid', '2', 'bloc', ''], err: err);
      const opts = StateManagementOption.values;

      expect(
        io.askChoice('State:', opts, label: (o) => o.name),
        equals(StateManagementOption.provider),
      );
      expect(
        io.askChoice('State:', opts, label: (o) => o.name),
        equals(StateManagementOption.bloc),
      );
      expect(
        io.askChoice(
          'State:',
          opts,
          label: (o) => o.name,
          defaultValue: StateManagementOption.riverpod,
        ),
        equals(StateManagementOption.riverpod),
      );
      expect(err.toString(), contains('Invalid choice'));

      final aliasIo = _makePromptIO([
        'go-router',
        'go_router_typed',
        'AUTO_ROUTE',
      ]);
      expect(
        aliasIo.askChoice(
          'Routing:',
          RoutingOption.values,
          label: (o) => o.name,
          aliases:
              (o) => switch (o) {
                RoutingOption.none => const [],
                RoutingOption.goRouter => const ['go-router', 'go_router'],
                RoutingOption.goRouterTyped => const [
                  'go-router-typed',
                  'go_router_typed',
                ],
                RoutingOption.autoRoute => const ['auto-route', 'auto_route'],
              },
        ),
        equals(RoutingOption.goRouter),
      );
      expect(
        aliasIo.askChoice(
          'Routing:',
          RoutingOption.values,
          label: (o) => o.name,
          aliases:
              (o) => switch (o) {
                RoutingOption.none => const [],
                RoutingOption.goRouter => const ['go-router', 'go_router'],
                RoutingOption.goRouterTyped => const [
                  'go-router-typed',
                  'go_router_typed',
                ],
                RoutingOption.autoRoute => const ['auto-route', 'auto_route'],
              },
        ),
        equals(RoutingOption.goRouterTyped),
      );
      expect(
        aliasIo.askChoice(
          'Routing:',
          RoutingOption.values,
          label: (o) => o.name,
          aliases:
              (o) => switch (o) {
                RoutingOption.none => const [],
                RoutingOption.goRouter => const ['go-router', 'go_router'],
                RoutingOption.goRouterTyped => const [
                  'go-router-typed',
                  'go_router_typed',
                ],
                RoutingOption.autoRoute => const ['auto-route', 'auto_route'],
              },
        ),
        equals(RoutingOption.autoRoute),
      );

      expect(
        () => io.askChoice<String>('Empty:', [], label: (o) => o),
        throwsA(isA<ArgumentError>()),
      );

      final eofIo = _makePromptIO([null]);
      expect(
        () => eofIo.askChoice('State:', opts, label: (o) => o.name),
        throwsA(isA<UserCancelledException>()),
      );
    });

    test('askBool parses yes/no/default and handles EOF', () {
      final err = StringBuffer();
      final io = _makePromptIO(['maybe', 'y', 'no', ''], err: err);

      expect(io.askBool('Continue?'), isTrue);
      expect(io.askBool('Continue?'), isFalse);
      expect(io.askBool('Continue?', defaultValue: true), isTrue);
      expect(err.toString(), contains('Please answer yes (y) or no (n).'));

      final eofIo = _makePromptIO([null]);
      expect(
        () => eofIo.askBool('Continue?'),
        throwsA(isA<UserCancelledException>()),
      );
    });

    test(
      'covers isInteractive, empty/whitespace text, out-of-range choice, case-insensitive labels, and prompt rendering',
      () {
        final interactiveIo = _makePromptIO([], isInteractive: true);
        final nonInteractiveIo = _makePromptIO([], isInteractive: false);
        expect(interactiveIo.isInteractive, isTrue);
        expect(nonInteractiveIo.isInteractive, isFalse);

        // Empty askText without defaultValue returns '' and whitespace-only trims to ''.
        final textOut = StringBuffer();
        final textIo = _makePromptIO(['', '   ', '  hello  '], out: textOut);
        expect(textIo.askText('Prompt'), equals(''));
        expect(textIo.askText('Prompt'), equals(''));
        expect(textIo.askText('Prompt'), equals('hello'));

        // Numeric out-of-range (0 and length+1) rejected, case-insensitive label accepted, (default) rendered.
        final choiceOut = StringBuffer();
        final choiceErr = StringBuffer();
        final choiceIo = _makePromptIO(
          ['0', '7', 'RIVERPOD'],
          out: choiceOut,
          err: choiceErr,
        );
        final picked = choiceIo.askChoice(
          'State:',
          StateManagementOption.values,
          label: (o) => o.name,
          defaultValue: StateManagementOption.provider,
        );
        expect(picked, equals(StateManagementOption.riverpod));
        expect(choiceOut.toString(), contains('(default)'));
        expect(choiceErr.toString(), contains('Invalid choice "0"'));
        expect(choiceErr.toString(), contains('Invalid choice "7"'));

        // askBool accepts yes/n/NO/YES and renders [Y/n] vs [y/N].
        final boolOut = StringBuffer();
        final boolIo = _makePromptIO(['yes', 'n', 'NO', 'YES'], out: boolOut);
        expect(boolIo.askBool('First?', defaultValue: true), isTrue);
        expect(boolIo.askBool('Second?', defaultValue: false), isFalse);
        expect(boolIo.askBool('Third?', defaultValue: true), isFalse);
        expect(boolIo.askBool('Fourth?', defaultValue: false), isTrue);
        expect(boolOut.toString(), contains('First? [Y/n]: '));
        expect(boolOut.toString(), contains('Second? [y/N]: '));
      },
    );
  });

  // ---------------------------------------------------------------------------
  // buildArgParser tests
  // ---------------------------------------------------------------------------
  group('buildArgParser', () {
    test('parses --help flag', () {
      final parser = buildArgParser();
      final result = parser.parse(['--help']);
      expect(result['help'], isTrue);
    });

    test('parses --version flag', () {
      final parser = buildArgParser();
      final result = parser.parse(['--version']);
      expect(result['version'], isTrue);
    });

    test('parses --dry-run flag', () {
      final parser = buildArgParser();
      final result = parser.parse(['--dry-run']);
      expect(result['dry-run'], isTrue);
    });

    test('parses --defaults / -y, --verbose, --output, and --org', () {
      final parser = buildArgParser();
      final result = parser.parse([
        '-y',
        '--verbose',
        '-o',
        '/tmp/apps',
        '--org',
        'com.example',
      ]);
      expect(result['defaults'], isTrue);
      expect(result['verbose'], isTrue);
      expect(result['output'], equals('/tmp/apps'));
      expect(result['org'], equals('com.example'));
    });

    test('parses --name option', () {
      final parser = buildArgParser();
      final result = parser.parse(['--name', 'my_app']);
      expect(result['name'], equals('my_app'));
    });

    test('parses --state-management option including new aliases', () {
      final parser = buildArgParser();
      expect(
        parser.parse(['--state-management', 'riverpod'])['state-management'],
        equals('riverpod'),
      );
      expect(
        parser.parse(['--state-management', 'riverpodGen'])['state-management'],
        equals('riverpodGen'),
      );
      expect(
        parser.parse([
          '--state-management',
          'riverpod-gen',
        ])['state-management'],
        equals('riverpod-gen'),
      );
      expect(
        parser.parse([
          '--state-management',
          'riverpod_gen',
        ])['state-management'],
        equals('riverpod_gen'),
      );
      expect(
        parser.parse(['--state-management', 'signals'])['state-management'],
        equals('signals'),
      );
    });

    test('parses --routing option case-insensitively including aliases', () {
      final parser = buildArgParser();
      expect(parser.parse(['--routing', 'goRouter'])['routing'], 'goRouter');
      expect(parser.parse(['--routing', 'go-router'])['routing'], 'go-router');
      expect(
        parser.parse(['--routing', 'go-router-typed'])['routing'],
        'go-router-typed',
      );
      expect(
        parser.parse(['--routing', 'AUTO-ROUTE'])['routing'],
        'AUTO-ROUTE',
      );
    });

    test('parses --platforms, --description, --quiet, and --no-color', () {
      final parser = buildArgParser();
      final result = parser.parse([
        '-p',
        'android,ios',
        '-d',
        'Sample app',
        '-q',
        '--no-color',
      ]);
      expect(result['platforms'], equals('android,ios'));
      expect(result['description'], equals('Sample app'));
      expect(result['quiet'], isTrue);
      expect(result['no-color'], isTrue);
    });

    test('rejects unknown --state-management value', () {
      final parser = buildArgParser();
      expect(
        () => parser.parse(['--state-management', 'getx']),
        throwsA(isA<FormatException>()),
      );
    });

    test('boolean flags default to false', () {
      final parser = buildArgParser();
      final result = parser.parse([]);
      expect(result['dry-run'], isFalse);
      expect(result['defaults'], isFalse);
      expect(result['verbose'], isFalse);
      expect(result['flex-color-scheme'], isFalse);
      expect(result['google-fonts'], isFalse);
      expect(result['local-storage'], isFalse);
      expect(result['secure-storage'], isFalse);
      expect(result['drift'], isFalse);
      expect(result['size-utils'], isFalse);
      expect(result['dotenv'], isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // promptUserPreferences tests
  // ---------------------------------------------------------------------------
  group('promptUserPreferences', () {
    test(
      'uses positional project name with --defaults in non-interactive mode',
      () async {
        final parser = buildArgParser();
        final args = parser.parse(['cool_app', '-y', '--routing', 'go-router']);
        final io = _makePromptIO([], isInteractive: false);

        final config = await promptUserPreferences(
          args,
          io: io,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
        );

        expect(config.projectName, equals('cool_app'));
        expect(config.stateManagement, equals(StateManagementOption.none));
        expect(config.routing, equals(RoutingOption.goRouter));
        expect(config.useFlexColorScheme, isFalse);
      },
    );

    test('throws CliUsageException on extra positional args', () async {
      final args = buildArgParser().parse(['app_one', 'app_two', '-y']);
      final io = _makePromptIO([], isInteractive: false);
      await expectLater(
        () => promptUserPreferences(args, io: io),
        throwsA(isA<CliUsageException>()),
      );
    });

    test(
      'throws CliUsageException when positional arg and --name are both set',
      () async {
        final args = buildArgParser().parse([
          'app_one',
          '--name',
          'app_two',
          '-y',
        ]);
        final io = _makePromptIO([], isInteractive: false);
        await expectLater(
          () => promptUserPreferences(args, io: io),
          throwsA(isA<CliUsageException>()),
        );
      },
    );

    test(
      'throws CliUsageException for invalid --org or missing non-interactive flags',
      () async {
        final parser = buildArgParser();
        final io = _makePromptIO([], isInteractive: false);

        await expectLater(
          () => promptUserPreferences(
            parser.parse(['my_app', '-y', '--org', 'invalid']),
            io: io,
          ),
          throwsA(isA<CliUsageException>()),
        );

        await expectLater(
          () => promptUserPreferences(parser.parse(['my_app']), io: io),
          throwsA(isA<CliUsageException>()),
        );
      },
    );

    test(
      'throws CliUsageException when project name collides with dependency',
      () async {
        final parser = buildArgParser();
        final io = _makePromptIO([], isInteractive: false);

        await expectLater(
          () => promptUserPreferences(
            parser.parse(['provider', '-y', '--state-management', 'provider']),
            io: io,
          ),
          throwsA(isA<CliUsageException>()),
        );

        await expectLater(
          () => promptUserPreferences(
            parser.parse(['build_runner', '-y', '--routing', 'auto-route']),
            io: io,
          ),
          throwsA(isA<CliUsageException>()),
        );
      },
    );

    test('prompts interactively when terminal is attached', () async {
      final args = buildArgParser().parse(['--org', 'com.example']);
      final io = _makePromptIO([
        'demo_app',
        'riverpod',
        '2',
        'y', // flex-color-scheme
        'y', // google-fonts
        'n', // local-storage
        'y', // secure-storage
        'y', // drift
        'yes', // size-utils
        '', // dotenv
      ], isInteractive: true);

      final config = await promptUserPreferences(
        args,
        io: io,
        logger: Logger(out: StringBuffer(), err: StringBuffer()),
      );

      expect(config.projectName, equals('demo_app'));
      expect(config.org, equals('com.example'));
      expect(config.stateManagement, equals(StateManagementOption.riverpod));
      expect(config.routing, equals(RoutingOption.goRouter));
      expect(config.useFlexColorScheme, isTrue);
      expect(config.useGoogleFonts, isTrue);
      expect(config.createLocalStorageService, isFalse);
      expect(config.createSecureStorageService, isTrue);
      expect(config.useDrift, isTrue);
      expect(config.initializeSizeUtils, isTrue);
      expect(config.initializeDotEnv, isFalse);
    });

    test(
      'trims --output, validates --platforms/--description, and parses case-insensitive --routing',
      () async {
        final args = buildArgParser().parse([
          'demo_app',
          '-y',
          '-o',
          '  /tmp/my_out  ',
          '-p',
          'Web, Android, web',
          '-d',
          '  My app description  ',
          '--routing',
          'GO-ROUTER',
          '--quiet',
          '--no-color',
        ]);
        final config = await promptUserPreferences(
          args,
          io: _makePromptIO([], isInteractive: false),
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
        );

        expect(config.outputDirectory, equals('/tmp/my_out'));
        expect(config.platforms, equals(['web', 'android']));
        expect(config.description, equals('My app description'));
        expect(config.routing, equals(RoutingOption.goRouter));
        expect(config.quiet, isTrue);
        expect(config.noColor, isTrue);
      },
    );

    test(
      'rejects invalid --routing and invalid --platforms with CliUsageException',
      () async {
        final parser = buildArgParser();
        final io = _makePromptIO([], isInteractive: false);

        await expectLater(
          () => promptUserPreferences(
            parser.parse(['demo_app', '-y', '--routing', 'unknown']),
            io: io,
          ),
          throwsA(isA<CliUsageException>()),
        );

        await expectLater(
          () => promptUserPreferences(
            parser.parse(['demo_app', '-y', '--platforms', 'fuchsia']),
            io: io,
          ),
          throwsA(isA<CliUsageException>()),
        );
      },
    );

    test(
      'recovers interactively when prompted project name collides with dependency',
      () async {
        final err = StringBuffer();
        final args = buildArgParser().parse([]);
        final io = _makePromptIO([
          'provider',
          'provider',
          'go-router',
          'n', // flex-color-scheme
          'n', // google-fonts
          'n', // local-storage
          'n', // secure-storage
          'n', // drift
          'n', // size-utils
          'n', // dotenv
          'provider',
          'safe_app',
        ], isInteractive: true);

        final config = await promptUserPreferences(
          args,
          io: io,
          logger: Logger(
            out: StringBuffer(),
            err: err,
            useColorOut: false,
            useColorErr: false,
          ),
        );

        expect(config.projectName, equals('safe_app'));
        expect(config.stateManagement, equals(StateManagementOption.provider));
        expect(config.routing, equals(RoutingOption.goRouter));
        expect(err.toString(), contains('conflicts with selected dependency'));
      },
    );

    test('propagates UserCancelledException on EOF', () async {
      final args = buildArgParser().parse([]);
      final io = _makePromptIO([null], isInteractive: true);

      await expectLater(
        () => promptUserPreferences(args, io: io),
        throwsA(isA<UserCancelledException>()),
      );
    });

    test(
      'detects dependency self-collisions for every supported package',
      () async {
        final parser = buildArgParser();
        final io = _makePromptIO([], isInteractive: false);

        final cases = <(String name, List<String> flags)>[
          ('provider', ['--state-management', 'provider']),
          ('flutter_riverpod', ['--state-management', 'riverpod']),
          ('riverpod_annotation', ['--state-management', 'riverpod-gen']),
          ('riverpod_generator', ['--state-management', 'riverpod_gen']),
          ('flutter_bloc', ['--state-management', 'bloc']),
          ('signals_flutter', ['--state-management', 'signals']),
          ('go_router', ['--routing', 'go_router']),
          ('go_router_builder', ['--routing', 'go-router-typed']),
          ('auto_route', ['--routing', 'auto_route']),
          ('auto_route_generator', ['--routing', 'auto_route']),
          ('build_runner', ['--routing', 'auto_route']),
          ('flex_color_scheme', ['--flex-color-scheme']),
          ('google_fonts', ['--google-fonts']),
          ('shared_preferences', ['--local-storage']),
          ('flutter_secure_storage', ['--secure-storage']),
          ('drift', ['--drift']),
          ('drift_flutter', ['--drift']),
          ('drift_dev', ['--drift']),
          ('flutter_dotenv', ['--dotenv']),
        ];

        for (final (pkg, flags) in cases) {
          await expectLater(
            () => promptUserPreferences(
              parser.parse([pkg, '-y', ...flags]),
              io: io,
            ),
            throwsA(
              isA<CliUsageException>().having(
                (e) => e.message,
                'message',
                contains(pkg),
              ),
            ),
            reason: 'Expected collision error for package $pkg',
          );
        }
      },
    );

    test(
      'partial flags in interactive mode prompt only for omitted flags',
      () async {
        final out = StringBuffer();
        final args = buildArgParser().parse([
          '--name',
          'partial_app',
          '--state-management',
          'bloc',
          '--no-flex-color-scheme',
          '--no-google-fonts',
          '--no-secure-storage',
          '--no-drift',
          '--no-dotenv',
          '--org',
          'io.my_org.app_2',
        ]);
        // Only routing, local-storage, and size-utils should be prompted.
        final io = _makePromptIO(
          ['auto_route', 'y', 'n'],
          out: out,
          isInteractive: true,
        );

        final config = await promptUserPreferences(
          args,
          io: io,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
        );

        expect(config.projectName, equals('partial_app'));
        expect(config.org, equals('io.my_org.app_2'));
        expect(config.stateManagement, equals(StateManagementOption.bloc));
        expect(config.routing, equals(RoutingOption.autoRoute));
        expect(config.useFlexColorScheme, isFalse);
        expect(config.useGoogleFonts, isFalse);
        expect(config.createLocalStorageService, isTrue);
        expect(config.createSecureStorageService, isFalse);
        expect(config.useDrift, isFalse);
        expect(config.initializeSizeUtils, isFalse);
        expect(config.initializeDotEnv, isFalse);

        final prompted = out.toString();
        expect(prompted, isNot(contains('Project Name')));
        expect(prompted, isNot(contains('Choose state management')));
        expect(prompted, isNot(contains('flex_color_scheme')));
        expect(prompted, isNot(contains('google_fonts')));
        expect(prompted, isNot(contains('SecureStorageService')));
        expect(prompted, isNot(contains('Drift')));
        expect(prompted, isNot(contains('flutter_dotenv')));
        expect(prompted, contains('Choose routing:'));
        expect(prompted, contains('LocalStorageService'));
        expect(prompted, contains('SizeUtils'));
      },
    );

    test(
      'supports snake_case --routing aliases, --no-* overrides, and multi-segment --org',
      () async {
        final parser = buildArgParser();
        final io = _makePromptIO([], isInteractive: false);

        final cfg1 = await promptUserPreferences(
          parser.parse([
            'alias_app',
            '-y',
            '--org',
            'io.my_org.app_2',
            '--routing',
            'go_router',
            '--no-flex-color-scheme',
            '--no-local-storage',
            '--no-size-utils',
            '--no-dotenv',
          ]),
          io: io,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
        );
        expect(cfg1.org, equals('io.my_org.app_2'));
        expect(cfg1.routing, equals(RoutingOption.goRouter));
        expect(cfg1.useFlexColorScheme, isFalse);
        expect(cfg1.createLocalStorageService, isFalse);
        expect(cfg1.initializeSizeUtils, isFalse);
        expect(cfg1.initializeDotEnv, isFalse);

        final cfg2 = await promptUserPreferences(
          parser.parse(['alias_app2', '-y', '--routing', 'auto_route']),
          io: io,
          logger: Logger(out: StringBuffer(), err: StringBuffer()),
        );
        expect(cfg2.routing, equals(RoutingOption.autoRoute));
      },
    );
  });

  // ---------------------------------------------------------------------------
  // CLI entry point smoke tests
  // ---------------------------------------------------------------------------
  group('CLI entry point', () {
    test('packageVersion matches pubspec.yaml version', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*(\S+)\s*$',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull);
      expect(packageVersion, equals(match!.group(1)));
    });

    test('--version matches packageVersion', () async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/create_flutter_app.dart',
        '--version',
      ]);
      expect(result.exitCode, equals(0));
      expect(
        result.stdout.toString().trim(),
        equals('create_flutter_app v$packageVersion'),
      );
    });

    test('--help shows positional project_name usage', () async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/create_flutter_app.dart',
        '--help',
      ]);
      expect(result.exitCode, equals(0));
      final stdoutText = result.stdout.toString();
      expect(
        stdoutText,
        contains('Usage: create_flutter_app [project_name] [options]'),
      );
      expect(stdoutText, contains('Examples:'));
      expect(stdoutText, contains('NO_COLOR'));
      expect(stdoutText, contains('Exit codes:'));
      expect(stdoutText, contains('64'));
      expect(stdoutText, contains('130'));
    });

    test('--no-color disables ANSI escape codes on stderr', () async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/create_flutter_app.dart',
        'my_app',
        '-y',
        '--no-color',
        '--org',
        'bad',
      ]);
      expect(result.exitCode, equals(64));
      expect(result.stderr.toString(), isNot(contains('\x1B[')));
    });

    test('invalid --org exits 64 without stack trace', () async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/create_flutter_app.dart',
        'my_app',
        '-y',
        '--org',
        'BadOrg',
      ]);
      expect(result.exitCode, equals(64));
      expect(result.stderr.toString(), contains('Organization'));
      expect(result.stderr.toString(), isNot(contains('#0')));
    });

    test('missing flags in non-interactive mode exits 64', () async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/create_flutter_app.dart',
        'my_app',
      ]);
      expect(result.exitCode, equals(64));
      expect(result.stderr.toString(), contains('non-interactive'));
    });

    test('NO_COLOR disables ANSI escape codes on stderr', () async {
      final result = await Process.run(
        Platform.resolvedExecutable,
        ['run', 'bin/create_flutter_app.dart', 'my_app', '-y', '--org', 'bad'],
        environment: {'NO_COLOR': '1'},
      );
      expect(result.exitCode, equals(64));
      expect(result.stderr.toString(), isNot(contains('\x1B[')));
    });
  });
}
