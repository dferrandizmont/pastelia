# Contributing to Pastelia

Bug reports, ideas, translations and pull requests are welcome. If you want to suggest a large change, open an issue first so we can agree on the approach.

## Project layout

The Flutter app lives in `app/`:

- `app/lib/engine/` — Pure Dart wallpaper engine (no Flutter imports): PRNG, deterministic math, OKLCH palettes, recipes and the 12 style generators.
- `app/lib/render/` & `app/shaders/` — Fragment shader loader, thumbnail cache, PNG export and the GLSL fragment shaders.
- `app/lib/catalog/` — Endless gallery sequence, color family filters and featured recipes.
- `app/lib/data/` — Local JSON storage for favorites and settings.
- `app/lib/platform/` — Platform channels and pickers (Android `WallpaperManager`, iOS Photos saving, system photo picker).
- `app/lib/ui/` — Screens, widgets and light/dark themes.
- `app/lib/l10n/` — Translations (`app_en.arb` is the template, `app_es.arb` is Spanish).
- `app/test/` — Unit, golden and widget tests.

## Building and testing

Requires Flutter (Dart SDK `^3.13.5`, see `app/pubspec.yaml`). From `app/`:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Both `flutter analyze` (zero warnings) and `flutter test` should pass before opening a pull request.

On Windows, if the project and the pub cache are on different drives, building an Android APK may need `-Pkotlin.incremental=false` passed to Gradle.

## Guidelines

- **Pure Dart engine:** keep `app/lib/engine/` free of Flutter imports so all style logic stays testable in plain Dart.
- **Reproducibility:** all randomness must come from `app/lib/engine/rng.dart`. Never use `dart:math`'s `Random`, `DateTime`, `hashCode` or map iteration order when computing a wallpaper. In `app/lib/engine/`, use `detmath.dart` for trigonometry and cube roots (only `sqrt`, `min` and `max` from `dart:math`).
- **Deterministic shaders:** do not generate randomness inside `.frag` shaders; noise is passed as a texture generated in Dart.
- **Recipe stability:** any visible change to an existing style must bump its `engineVersion` and keep the previous shader so saved recipes still render the same image. If golden files in `app/test/golden/` change, explain why in the pull request.
- **Offline and private by design:** do not add packages that require network access, analytics, ads or broad storage permissions. Android release builds must not declare `INTERNET`.
- **Translations:** put all user-facing strings in `app/lib/l10n/` (`app_en.arb` and `app_es.arb`) rather than hardcoding text in widgets. Keep the tone plain and friendly, with no emojis.
- **Version sync:** `app/lib/app/version.dart` must match `version:` in `app/pubspec.yaml` (checked by a test).

## Reporting bugs or translating

- Open a GitHub issue or email **pastelia@mainshai.com** with your device, OS version and steps to reproduce.
- For translations, copy `app/lib/l10n/app_en.arb` to `app_<locale>.arb`, translate the values while keeping placeholders intact, add a label key for the new language to the ARB files, and run `flutter gen-l10n` from `app/`. To show the new language in the Settings selector, also add it to `AppLanguage` in `app/lib/data/settings_store.dart`, map it to its `Locale` in `app/lib/ui/app.dart`, and add its label to `_languageName` in `app/lib/ui/screens/settings_screen.dart`.

## License

Pastelia is licensed under [GPL-3.0](LICENSE). Contributions are accepted under the same license.
