# create_flutter_app

A simple CLI tool to scaffold Flutter projects with custom setups. Inspired by `create-t3-app`, but built for Flutter!

---

## 🚀 Features

- Interactive prompts to configure your Flutter project
- Non-interactive mode via CLI flags (with `--defaults` / `-y` for partial flag usage)
- Dry-run mode to preview dependencies, generated files, and modified files without touching the file system
- State management scaffolding: Provider, Riverpod (`NotifierProvider`), or BLoC/Cubit
- Routing scaffolding: GoRouter or AutoRoute (runs `build_runner` automatically)
- Optional `flex_color_scheme` theming setup (`^8.2.0` pinned for Flutter 3.47+ compatibility)
- Optional `LocalStorageService` using `shared_preferences`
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
  --no-local-storage \
  --no-size-utils \
  --dotenv
```

Preview what would be created without modifying the file system:

```sh
create_flutter_app demo_app --dry-run -y --state-management riverpod --routing auto-route --flex-color-scheme --local-storage --size-utils --dotenv
```

You can also import the programmatic API from the barrel library:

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
| `--state-management <option>` | `-s` | State management solution (`none`, `provider`, `riverpod`, `bloc`). |
| `--routing <option>` | `-r` | Routing solution (`none`, `goRouter`, `autoRoute`). Also accepts kebab-case and snake_case aliases: `go-router`, `auto-route`, `go_router`, `auto_route`. |
| `--[no-]flex-color-scheme` | | Include `flex_color_scheme` for theming. Defaults to `false`. |
| `--[no-]local-storage` | | Generate a `LocalStorageService` using `shared_preferences`. Defaults to `false`. |
| `--[no-]size-utils` | | Generate a `SizeUtils` helper for responsive design. Defaults to `false`. |
| `--[no-]dotenv` | | Generate `.env` and `.env.example` files and `flutter_dotenv` setup. Defaults to `false`. |

### Output Streams & `NO_COLOR`

- Standard informational, success, and dry-run output is written to `stdout`.
- Warnings, errors, and `--verbose` debug logs are written to `stderr`.
- `--quiet` (`-q`) suppresses informational, success, plain, and debug output while keeping warnings and errors on `stderr`.
- ANSI color output is automatically disabled for non-TTY streams, when `--no-color` is passed, or when the `NO_COLOR` environment variable is set to a non-empty value.

---

## 🎛️ Interactive Prompts

When running without flags (or with missing options and without `-y`), `create_flutter_app` guides you through the following choices:

- **Project Name:** The name of your new Flutter project (snake_case, max 64 characters, no Dart keywords or collisions with selected dependencies). Used as the directory name.
- **State Management:** Choose your preferred state management solution:
  - `none`: No specific state management boilerplate.
  - `provider`: Integrates the `provider` package for simple state management.
  - `riverpod`: Sets up `flutter_riverpod` using the modern `NotifierProvider` API.
  - `bloc`: Configures the project with `flutter_bloc` and a `CounterCubit` example.
- **Routing:** Select a routing solution for navigation:
  - `none`: Basic Flutter Navigator 1.0.
  - `goRouter`: Integrates the `go_router` package for declarative routing.
  - `autoRoute`: Integrates the `auto_route` package with `auto_route_generator` and `build_runner`, runs `build_runner` automatically during scaffolding, and configures `routerConfig: appRouter.config()`.
    - After adding or modifying `@RoutePage()` routes, regenerate route code with:
      ```sh
      dart run build_runner build --delete-conflicting-outputs
      ```
- **Use `flex_color_scheme` for theming:** (yes/no)
  - If `yes`, includes `flex_color_scheme` (`^8.2.0`) with a pre-configured light and dark `AppTheme`.
- **Create a `LocalStorageService` using `shared_preferences`:** (yes/no)
  - If `yes`, generates a type-safe `LocalStorageService` wrapper around `shared_preferences`.
- **Initialize `SizeUtils` for responsive design:** (yes/no)
  - If `yes`, generates a `SizeUtils` helper that scales dimensions relative to a design baseline using `MediaQuery.sizeOf(context)`.
- **Initialize `flutter_dotenv` for environment variables:** (yes/no)
  - If `yes`, generates `.env` and `.env.example`, registers `.env` under `flutter: assets:` in `pubspec.yaml`, adds `.env` entries to `.gitignore`, and initializes `flutter_dotenv`.

> **Security note (`.env` assets):** Flutter bundles declared assets directly into the client application in plaintext. Never place real secrets, private keys, or sensitive credentials in `.env` — only store public client configuration (such as API base URLs or feature flags) and keep sensitive values on a backend server.

---

## 📸 Example Usage

![Example Usage](assets/usage_example.png)
