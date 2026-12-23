# Bundled typefaces

TripMate V8 includes the following font files so its typography works without a runtime font download.

| Typeface | Project family | Source | Licence |
| --- | --- | --- | --- |
| Plus Jakarta Sans (variable font) | TripMateSans | [Google Fonts source](https://github.com/google/fonts/tree/main/ofl/plusjakartasans) | SIL Open Font License 1.1; see assets/fonts/PlusJakartaSans-OFL.txt |
| DM Serif Display (regular) | TripMateEditorial | [Google Fonts source](https://github.com/google/fonts/tree/main/ofl/dmserifdisplay) | SIL Open Font License 1.1; see assets/fonts/DMSerifDisplay-OFL.txt |

The font binaries and original licence texts are under `assets/fonts`. Families are declared in `pubspec.yaml` and selected by `lib/theme/app_theme.dart` / `font_config.dart`. The update installer preserves an existing custom font configuration and adds bundled defaults only when needed.

Destination photograph attribution remains in `IMAGE_CREDITS.md`.
