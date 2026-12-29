# create_flutter_app

A simple CLI tool to scaffold Flutter projects with custom setups. Inspired by `create-t3-app`, but built for Flutter!

---

## 🚀 Features

- Modern Clack-style interactive wizard (`◆`/`│`/`└`) with welcome banner, inline option descriptions, and rounded `Configuration` & `Next steps` cards
- Fast scaffolding pipeline: `--no-pub` on `flutter create` when adding deps, single combined `flutter pub add` (`dev:` prefix), parallel file writes, and scoped `dart format lib test`
- TTY-safe animated spinner with dynamic `[k/N]` step progress, elapsed timing, and default subprocess timeouts
- Non-interactive mode via CLI flags (with `--defaults` / `-y` for partial flag usage)
- Dry-run mode to preview configuration, dependencies, generated files, and modified files without touching the file system
- State management scaffolding: Provider, Riverpod (`NotifierProvider`), Riverpod Generator (`@riverpod`), BLoC/Cubit, or Signals (`signals_flutter`)
- Routing scaffolding: GoRouter, GoRouter Typed (`@TypedGoRoute` + `go_router_builder`), or AutoRoute (runs `build_runner` automatically)
- Optional `flex_color_scheme` (`^8.2.0`) and `google_fonts` (`^8.0.0`) theming setup (composable or standalone)
- Optional persistence: `LocalStorageService` (`shared_preferences`), `SecureStorageService` (`flutter_secure_storage`), and `AppDatabase` (`drift` + `drift_flutter`)
- Optional `SizeUtils` helper for responsive design (`MediaQuery.sizeOf`)
- Optional `flutter_dotenv` setup with `.env`, `.env.example`, `pubspec.yaml` asset registration, and `.gitignore` entries
- Matching, passing `test/widget_test.dart` generated for every state management and routing combination
- Standard `lib/` folder structure (`features`, `models`, `services`, `utils`, `constants`)
- Clean stdout/stderr separation and `NO_COLOR` environment variable support
- One-liner setup from anywhere

---

## 🧪 Getting Started

### Check it out on pub.dev

You can find the `create_flutter_app` package on [pub.dev](https://pub.dev/packages/create_flutter_app).

### Install globally

To use the CLI tool, you need to activate it globally using Dart's package manager:

```sh
dart pub global activate create_flutter_app
```

### Usage

Once installed, you can run the tool from any directory:

```sh
create_flutter_app
```

This will start an interactive prompt that guides you through the project setup.

You can pass the project name positionally (or with `--name` / `-n`, but not both) and combine it with flags. Add `--defaults` / `-y` to accept defaults for any options you omit so the command runs non-interactively:

```sh
create_flutter_app my_app -y --state-management riverpod --routing go-router --flex-color-scheme
```

To run non-interactively without `-y`, specify every option flag explicitly (use `--no-*` to disable boolean options):

```sh
create_flutter_app my_app \
  --state-management riverpod \
  --routing auto-route \
  --platforms android,ios,web \
  --description "My Flutter app" \
  --flex-color-scheme \
  --google-fonts \
  --no-local-storage \
  --secure-storage \
  --no-drift \
  --no-size-utils \
  --dotenv
```

Preview what would be created without modifying the file system:

```sh
create_flutter_app demo_app --dry-run -y \
  --state-management riverpod-gen \
  --routing go-router-typed \
  --flex-color-scheme \
  --google-fonts \
  --secure-storage \
  --drift \
  --dotenv
```

Build a standalone native executable locally:

```sh
dart compile exe bin/create_flutter_app.dart -o build/create_flutter_app
./build/create_flutter_app --version
```

You can also import the programmatic API (`Config`, `CliTheme`, `Logger`, `PromptIO`, `ProcessRunner`, `ScaffoldPlan`, `scaffoldProject`, etc.) from the barrel library:

```dart
import 'package:create_flutter_app/create_flutter_app.dart';
```

---

## ⚙️ CLI Options

| Flag / Option | Short | Description |
|---|---|---|
| `[project_name]` | | Optional positional project name (snake_case). Mutually exclusive with `--name`. |
| `--help` | `-h` | Show the help message and exit. |
| `--version` | `-v` | Print the tool version and exit. |
| `--dry-run` | | Print what would be created without running any commands or writing any files. |
| `--defaults` | `-y` | Use default values for any unspecified options without prompting. |
| `--verbose` | | Enable debug logging (written to `stderr`) and full command output. |
| `--quiet` | `-q` | Suppress informational output (warnings and errors are still shown). |
| `--no-color` | | Disable ANSI color output on both `stdout` and `stderr`. |
| `--name <name>` | `-n` | Project name (snake_case). Skips the interactive name prompt. |
| `--output <dir>` | `-o` | Parent directory where the project folder will be created. |
| `--org <org>` | | Organization in reverse-domain notation (e.g., `com.example`). |
| `--platforms <list>` | `-p` | Comma-separated target platforms (`android`, `ios`, `web`, `linux`, `macos`, `windows`). |
| `--description <text>` | `-d` | Project description passed to `flutter create --description`. |
| `--state-management <option>` | `-s` | State management solution (`none`, `provider`, `riverpod`, `riverpodGen`/`riverpod-gen`/`riverpod_gen`, `bloc`, `signals`). |
| `--routing <option>` | `-r` | Routing solution (`none`, `goRouter`, `goRouterTyped`, `autoRoute`). Also accepts kebab-case and snake_case aliases: `go-router`, `go-router-typed`, `auto-route`, `go_router`, `go_router_typed`, `auto_route`. |
| `--[no-]flex-color-scheme` | | Include `flex_color_scheme` (`^8.2.0`) for theming. Defaults to `false`. |
| `--[no-]google-fonts` | | Include `google_fonts` (`^8.0.0`) for typography theming (works standalone or with `flex_color_scheme`). Defaults to `false`. |
| `--[no-]local-storage` | | Generate a `LocalStorageService` using `shared_preferences`. Defaults to `false`. |
| `--[no-]secure-storage` | | Generate a `SecureStorageService` using `flutter_secure_storage`. Defaults to `false`. |
| `--[no-]drift` | | Generate a Drift SQLite `AppDatabase` scaffold (`drift`, `drift_flutter`, `drift_dev`, `build_runner`). Defaults to `false`. |
| `--[no-]size-utils` | | Generate a `SizeUtils` helper for responsive design. Defaults to `false`. |
| `--[no-]dotenv` | | Generate `.env` and `.env.example` files and `flutter_dotenv` setup. Defaults to `false`. |

### Output Streams, `NO_COLOR` & Exit Codes

- Standard informational, success, and dry-run output is written to `stdout`.
- Warnings, errors, and `--verbose` debug logs are written to `stderr`.
- `--quiet` (`-q`) suppresses informational, success, plain, and debug output while keeping warnings and errors on `stderr`.
- ANSI color output is automatically disabled for non-TTY streams, when `--no-color` is passed, or when the `NO_COLOR` environment variable is set to a non-empty value.

| Exit Code | Meaning |
|---|---|
| `0` | Success (`--help`, `--version`, `--dry-run`, or scaffold completed) |
| `1` | Scaffolding, filesystem, subprocess, or unexpected error |
| `64` | Invalid CLI usage, invalid flag/name/org/platforms, or missing non-interactive options (`EX_USAGE`) |
| `130` | Cancelled by user (`SIGINT` / EOF) |

---

## 🎛️ Interactive Prompts

When running without flags (or with missing options and without `-y`), `create_flutter_app` guides you through the following choices:

- **Project Name:** The name of your new Flutter project (snake_case, max 64 characters, no Dart keywords or collisions with selected dependencies). Used as the directory name.
- **State Management:** Choose your preferred state management solution:
  - `none`: No specific state management boilerplate.
  - `provider`: Integrates the `provider` package for simple state management.
  - `riverpod`: Sets up `flutter_riverpod` using the modern `NotifierProvider` API.
  - `riverpodGen`: Sets up `flutter_riverpod`, `riverpod_annotation`, `riverpod_generator`, and `build_runner` with an `@riverpod` notifier.
  - `bloc`: Configures the project with `flutter_bloc` and a `CounterCubit` example.
  - `signals`: Sets up `signals_flutter` with a reactive `counterSignal` and `SignalBuilder` widget.
- **Routing:** Select a routing solution for navigation:
  - `none`: Basic Flutter Navigator 1.0.
  - `goRouter`: Integrates the `go_router` package for declarative routing.
  - `goRouterTyped`: Integrates `go_router` + `go_router_builder` + `build_runner` with `@TypedGoRoute` routes (`with $HomeRoute`).
  - `autoRoute`: Integrates the `auto_route` package with `auto_route_generator` and `build_runner`, runs `build_runner` automatically during scaffolding, and configures `routerConfig: appRouter.config()`.
  - After adding or modifying annotated routes, providers, or Drift tables, regenerate code with:
    ```sh
    dart run build_runner build --delete-conflicting-outputs
    ```
- **Use `flex_color_scheme` for theming:** (yes/no)
  - If `yes`, includes `flex_color_scheme` (`^8.2.0`) with a pre-configured light and dark `AppTheme`.
- **Use `google_fonts` for typography theming:** (yes/no)
  - If `yes`, includes `google_fonts` (`^8.0.0`) wired into `AppTheme` (composable with `flex_color_scheme` or standalone Material 3) and configures `GoogleFonts.config.allowRuntimeFetching = false` in `test/widget_test.dart`.
- **Create a `LocalStorageService` using `shared_preferences`:** (yes/no)
  - If `yes`, generates a type-safe `LocalStorageService` wrapper around `shared_preferences`.
- **Create a `SecureStorageService` using `flutter_secure_storage`:** (yes/no)
  - If `yes`, generates a `SecureStorageService` wrapper around `flutter_secure_storage` for encrypted token/credential storage.
- **Initialize Drift for local SQLite storage:** (yes/no)
  - If `yes`, adds `drift`, `drift_flutter`, `drift_dev`, and `build_runner`, generates `lib/database/app_database.dart` with a starter table, and runs `build_runner` automatically.
- **Initialize `SizeUtils` for responsive design:** (yes/no)
  - If `yes`, generates a `SizeUtils` helper that scales dimensions relative to a design baseline using `MediaQuery.sizeOf(context)`.
- **Initialize `flutter_dotenv` for environment variables:** (yes/no)
  - If `yes`, generates `.env` and `.env.example`, registers `.env` under `flutter: assets:` in `pubspec.yaml`, adds `.env` entries to `.gitignore`, and initializes `flutter_dotenv`.

> **Security note (`.env` assets):** Flutter bundles declared assets directly into the client application in plaintext. Never place real secrets, private keys, or sensitive credentials in `.env` — only store public client configuration (such as API base URLs or feature flags) and keep sensitive values on a backend server.

---

## ⚡ Benchmarks & Evaluation Suite

Run the built-in benchmark and evaluation tools to verify correctness and measure performance or regressions:

```sh
# Run the 3,474-check evaluation harness (all 3,072 combinations + Dart syntax + adversarial edge cases)
dart run tool/eval.dart

# Run pure-Dart microbenchmarks
dart run tool/bench.dart --runs 5

# Include live end-to-end Flutter scaffolding benchmarks and save JSON
dart run tool/bench.dart --runs 5 --e2e --json > baseline.json

# Compare two benchmark snapshots for speedups or regressions
dart run tool/bench.dart --compare baseline.json current.json
```

---

## 📸 Example Usage

![Example Usage](assets/usage_example.png)
