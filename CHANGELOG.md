## 1.3.0

- **Removed** GetX state management option and dropped unmaintained `prompts` and unused `ansicolor` dependencies.
- **Added** AutoRoute (`auto_route`) and typed GoRouter (`goRouterTyped` / `go_router_builder`) routing options, Riverpod codegen (`riverpodGen` / `riverpod_generator`) and Signals (`signals` / `signals_flutter`) state management options, `google_fonts` (`^8.0.0`) typography theming, `SecureStorageService` (`flutter_secure_storage`), and Drift (`drift` + `drift_flutter` + `drift_dev`) SQLite database scaffolding — with deduplicated `build_runner` dependencies and automatic `dart run build_runner build --delete-conflicting-outputs` execution.
- **Added** non-interactive CLI options: positional project name, `--name` (`-n`), `--defaults` (`-y`), `--output` (`-o`), `--org`, `--platforms` (`-p`), `--description` (`-d`), `--verbose`, `--quiet` (`-q`), `--no-color`, `--state-management` (`-s`, including `riverpodGen`/`riverpod-gen` and `signals`), `--routing` (`-r`, including `goRouterTyped`/`go-router-typed`), and negatable flags (`--[no-]flex-color-scheme`, `--[no-]google-fonts`, `--[no-]local-storage`, `--[no-]secure-storage`, `--[no-]drift`, `--[no-]size-utils`, `--[no-]dotenv`).
- **Added** barrel library export (`package:create_flutter_app/create_flutter_app.dart`), TTY-safe progress spinner with elapsed time and dynamic step counts, and subprocess timeouts.
- **Added** `--dry-run` flag (backed by a shared `ScaffoldPlan`) to preview dependencies, generated files, and modified files without touching the file system.
- **Added** `--version` (`-v`) flag backed by single-source `packageVersion`.
- **Added** validation for project names (snake_case, no reserved Dart keywords, max 64 chars, no dependency name collisions) and `--org` reverse-domain format.
- **Added** standard `lib/` folder structure (`features/`, `models/`, `services/`, `utils/`, `constants/`, with `.gitkeep` for empty directories).
- **Added** `flex_color_scheme` theming support (pinned to `^8.2.0` for Flutter 3.47+ compatibility) with pre-configured light and dark `AppTheme`.
- **Added** `LocalStorageService` scaffold using `shared_preferences`.
- **Added** `SizeUtils` responsive design helper updated to use `MediaQuery.sizeOf(context)`.
- **Added** `flutter_dotenv` setup with `.env` and `.env.example` generation, automatic `pubspec.yaml` asset registration, and exact-line `.gitignore` patching.
- **Added** BLoC / Cubit (`CounterCubit`) and Riverpod (`NotifierProvider`) scaffolding.
- **Added** matching, passing `test/widget_test.dart` generation for every state management and routing combination.
- **Added** `dart format lib test` pass applied to generated projects after scaffolding.
- **Added** reproducible benchmark suite (`tool/bench.dart` with microbenchmarks, `--e2e`, `--json`, and `--compare`) and 3,474-check evaluation harness (`tool/eval.dart` covering all 3,072 combinations, Dart syntax validity, adversarial edge cases, CLI contracts, and rollback integrity).
- **Improved** CLI UI & UX with zero-dependency `CliTheme`, welcome banner, Clack-style vertical-rail interactive wizard with inline option descriptions, rounded `Configuration` and `Next steps` cards, bright cyan spinner frames, and styled `--help`.
- **Improved** scaffolding and pure-Dart performance: `--no-pub` on `flutter create` when adding deps, single combined `flutter pub add` using `dev:` prefixes, parallel directory creation & file writes via `Future.wait`, zero-allocation ASCII validators, `LineSplitter` file patching, and single-pass `ScaffoldPlan` construction.
- **Improved** CLI reliability with typed exceptions (`CliUsageException`, `UserCancelledException`, `ScaffoldException`), EOF-safe interactive prompting, `NO_COLOR`-aware logger with stdout/stderr separation, injectable `ProcessRunner` (with Windows caret escaping, timeouts, and stdout/stderr diagnostics), modular immutable templates, and safe rollback/`SIGINT`/`SIGTERM` cleanup.
- **Improved** project quality with stricter analysis options (`strict-casts`, `strict-inference`, `strict-raw-types`, `public_member_api_docs`, `cancel_subscriptions`, `prefer_final_locals`, `unawaited_futures`, etc.), 162 passing tests, CI hardening (Dart `3.7.2` + `stable` matrix, `dart doc --validate-links`, publish dry-run, and compiled binary smoke test), and updated documentation.

## 1.0.0

- Initial release.
