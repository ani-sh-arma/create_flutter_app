import 'dart:io';

import 'package:args/args.dart';
import 'package:create_flutter_app/cli.dart';
import 'package:create_flutter_app/logger.dart';
import 'package:create_flutter_app/scaffolder.dart';
import 'package:create_flutter_app/src/exceptions.dart';
import 'package:create_flutter_app/version.dart';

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
    stdout.writeln('create_flutter_app — scaffold a new Flutter project\n');
    stdout.writeln('Usage: create_flutter_app [project_name] [options]\n');
    stdout.writeln(parser.usage);
    exit(0);
  }

  if (args['version'] as bool) {
    stdout.writeln('create_flutter_app v$packageVersion');
    exit(0);
  }

  defaultLogger = Logger(verbose: args['verbose'] as bool);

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
  }
}
