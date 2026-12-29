import 'dart:io';

import 'package:args/args.dart';
import 'package:create_flutter_app/create_flutter_app.dart';

Future<void> main(List<String> arguments) async {
  final parser = buildArgParser();

  late final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}');
    stderr.writeln('Usage: create_flutter_app [project_name] [options]\n');
    stderr.writeln(parser.usage);
    exit(64); // EX_USAGE
  }

  if (args['help'] as bool) {
    final noColor =
        (args['no-color'] as bool) ||
        Platform.environment['NO_COLOR']?.isNotEmpty == true;
    final theme = CliTheme(useColor: !noColor && stdout.supportsAnsiEscapes);

    stdout.writeln(theme.renderBanner(packageVersion));
    stdout.writeln('');
    stdout.writeln(
      '${theme.accent('Usage:')} create_flutter_app [project_name] [options]\n',
    );
    stdout.writeln(
      '${theme.accent('Arguments:')}\n'
      '  [project_name]    Optional snake_case Flutter project name '
      '(alternative to --name).\n',
    );
    stdout.writeln(theme.accent('Options:'));
    stdout.writeln(parser.usage);
    stdout.writeln(
      '\n${theme.accent('Examples:')}\n'
      '  ${theme.bold('create_flutter_app')}\n'
      '  ${theme.bold('create_flutter_app my_app -y')}\n'
      '  ${theme.bold('create_flutter_app my_app --state-management riverpod --routing go-router --flex-color-scheme')}\n'
      '  ${theme.bold('create_flutter_app my_app -y --platforms android,ios,web --description "My Flutter app"')}\n'
      '  ${theme.bold('create_flutter_app my_app -y --dry-run')}\n'
      '\n${theme.accent('Environment:')}\n'
      '  NO_COLOR          Set to any non-empty value to disable ANSI color output.\n'
      '\n${theme.accent('Exit codes:')}\n'
      '  0                 Success\n'
      '  1                 Scaffolding or unexpected error\n'
      '  64                Invalid CLI usage or arguments (EX_USAGE)\n'
      '  130               Cancelled by user (SIGINT / EOF)',
    );
    exit(0);
  }

  if (args['version'] as bool) {
    stdout.writeln('create_flutter_app v$packageVersion');
    exit(0);
  }

  final noColor = args['no-color'] as bool;
  defaultLogger = Logger(
    verbose: args['verbose'] as bool,
    quiet: args['quiet'] as bool,
    noColor: noColor,
    useColorOut: noColor ? false : null,
    useColorErr: noColor ? false : null,
  );

  try {
    final config = await promptUserPreferences(args, logger: defaultLogger);
    await scaffoldProject(config, logger: defaultLogger);
  } on CliUsageException catch (e) {
    defaultLogger.error(e.message);
    exit(e.exitCode);
  } on UserCancelledException catch (e) {
    defaultLogger.warning(e.message);
    exit(e.exitCode);
  } on ScaffoldException catch (e) {
    defaultLogger.error(e.message);
    if (e.details != null && e.details!.isNotEmpty) {
      defaultLogger.error(e.details!);
    }
    exit(e.exitCode);
  } on Object catch (e, st) {
    defaultLogger.error('Unexpected error: $e');
    defaultLogger.debug('$st');
    exit(1);
  }
}
