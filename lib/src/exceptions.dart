/// Thrown when the CLI is invoked with invalid arguments or missing required
/// options in non-interactive mode.
class CliUsageException implements Exception {
  /// A human-readable description of the usage error.
  final String message;

  /// The process exit code to return (defaults to `EX_USAGE`, 64).
  final int exitCode;

  /// Creates a [CliUsageException].
  const CliUsageException(this.message, {this.exitCode = 64});

  @override
  String toString() => 'CliUsageException: $message';
}

/// Thrown when the user cancels execution (e.g., Ctrl+C or EOF on stdin).
class UserCancelledException implements Exception {
  /// A human-readable description of the cancellation.
  final String message;

  /// The process exit code to return (130, matching POSIX SIGINT convention).
  final int exitCode;

  /// Creates a [UserCancelledException].
  const UserCancelledException([this.message = 'Cancelled by user.'])
    : exitCode = 130;

  @override
  String toString() => 'UserCancelledException: $message';
}

/// Thrown when scaffolding fails due to a process, filesystem, or template
/// error.
class ScaffoldException implements Exception {
  /// A concise human-readable description of the failure.
  final String message;

  /// Optional diagnostic details (such as stderr output).
  final String? details;

  /// The process exit code to return (defaults to 1).
  final int exitCode;

  /// Creates a [ScaffoldException].
  const ScaffoldException(this.message, {this.details, this.exitCode = 1});

  @override
  String toString() {
    if (details == null || details!.isEmpty) {
      return 'ScaffoldException: $message';
    }
    return 'ScaffoldException: $message\n$details';
  }
}
