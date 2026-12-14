# The theme

How `.widgettino/tokens.json` becomes `lib/theme/`, with the brief's fonts bundled into the app. implement-screen follows this when `lib/theme/app_theme.dart` is missing, and only the Fonts part when the theme exists but a family's files are missing. The theme phase of implement follows the same page. Every value comes from the tokens; nothing is invented.

Token names become Dart names in lowerCamelCase: `muted-foreground` is `mutedForeground`, `primary-foreground` is `primaryForeground`, and a name that starts with a digit spells the digit as repeated letters, so `2xl` is `xxl`. The families are spelled as `fonts` in the tokens spells them, in `pubspec.yaml` and in the theme alike.

## Fonts

1. Take `fonts.heading` and `fonts.body` from the tokens, each with its `family` and `weights`. Build one spec per family, `<family>:<weights comma-separated>`, such as `Fraunces:600` and `Inter:400,600`. A family that is both gets one spec with the weights of both.
2. Run the fetch script as `SKILL.md` says, from the project root, with `--dest assets/fonts`. It saves each family under `assets/fonts/<family folder>/`, the family in lowercase with spaces as underscores, with its license file, and prints `opsz<TAB><family><TAB><default>` for a family whose variable file has an optical-size axis, and `height<TAB><family><TAB><ratio>` for a family whose file states its vertical metrics: the line height pen.dev draws, as a multiple of the font size.
3. Declare the files in `pubspec.yaml`, under the `flutter:` section that `uses-material-design: true` is in, keeping that line and everything else. Add only entries that are missing:

   ```yaml
   flutter:
     uses-material-design: true
     assets:
       - assets/fonts/fraunces/OFL.txt
       - assets/fonts/inter/OFL.txt
     fonts:
       - family: Fraunces
         fonts:
           - asset: assets/fonts/fraunces/Fraunces-VariableFont.ttf
       - family: Inter
         fonts:
           - asset: assets/fonts/inter/Inter-VariableFont.ttf
   ```

   A variable file is one asset without `weight`, because `FontWeight` sets its `wght` axis on Flutter 3.41 and later. A static family lists one asset per file, with `weight: <n>` and, for an italic file, `style: italic`. The license files go under `assets:` so the app can load them.
4. Write `lib/theme/fonts.dart`, which registers each license, and call it from `main()` before `runApp`:

   ```dart
   import 'package:flutter/foundation.dart';
   import 'package:flutter/services.dart';

   /// Registers the licenses of the bundled font families with [LicenseRegistry].
   void registerFontLicenses() {
     LicenseRegistry.addLicense(() async* {
       for (final font in const [
         ('Fraunces', 'assets/fonts/fraunces/OFL.txt'),
         ('Inter', 'assets/fonts/inter/OFL.txt'),
       ]) {
         final text = await rootBundle.loadString(font.$2);
         yield LicenseEntryWithLineBreaks([font.$1], text);
       }
     });
   }
   ```

When the script exits 3, skip 3 and 4, write the theme below with the families anyway, and report it: the app draws its fallback font until the files are fetched, and a rerun fetches them, because the Fonts part runs whenever a family's files are missing.

## Files

| File | Holds |
| --- | --- |
| `lib/theme/app_colors.dart` | `AppColors`, a `ThemeExtension` with one `Color` per token of `colors`, and `light` and `dark` constants from the two modes |
| `lib/theme/app_spacing.dart` | `AppSpacing`, a `ThemeExtension` with one `double` per token of `spacing` |
| `lib/theme/app_radius.dart` | `AppRadius`, a `ThemeExtension` with one `double` per token of `radius` |
| `lib/theme/app_typography.dart` | `AppTypography`, a `ThemeExtension` with one `TextStyle` per token of `font_sizes` |
| `lib/theme/app_theme.dart` | `AppTheme.light()` and `AppTheme.dark()`, and the `BuildContext` extension the widgets read the tokens through |
| `lib/theme/fonts.dart` | `registerFontLicenses()`, above |
| `lib/theme/theme.dart` | Exports the six files, so a widget imports `package:<app>/theme/theme.dart` |

Each `ThemeExtension` has a `const` constructor with every field `required`, `copyWith` with every field optional, and `lerp` that interpolates each field (`Color.lerp`, `lerpDouble`, `TextStyle.lerp`) and returns `this` when `other` is not the same type.

### Colors

```dart
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({required this.background, required this.foreground, /* one per token */});

  static const light = AppColors(
    background: Color(0xFFF5F6F2),
    foreground: Color(0xFF1B2318),
    // every token of colors.light
  );

  static const dark = AppColors(
    // every token of colors.dark
  );

  final Color background;
  final Color foreground;
  // ...
}
```

A token `#RRGGBB` is `Color(0xFFRRGGBB)`; `#RRGGBBAA` is `Color(0xAARRGGBB)`.

### Spacing and radius

`AppSpacing.standard` and `AppRadius.standard` hold the token values as `double`s, such as `xs: 4, s: 8, m: 12, l: 16, xl: 24, xxl: 32` and `s: 8, m: 12, l: 20, pill: 999`.

### Typography

One `TextStyle` per font size token, without a color, so the widgets set the color from `AppColors`:

| Style | Family | Weight |
| --- | --- | --- |
| `display`, `headline`, `title`, `label` | The heading family | The heaviest weight of `fonts.heading.weights` |
| `body`, `caption` | The body family | The lightest weight of `fonts.body.weights` |
| `bodyStrong`, `captionStrong` | The body family | The heaviest weight of `fonts.body.weights`, only when it lists more than one |

A size the design draws in the other family, as the `--tree` of a frame shows, takes that family. Every style of a family whose fetch printed an `opsz` line sets `fontVariations: const [FontVariation('opsz', <default>)]`, with the default the script printed and never the font size: pen.dev draws a variable font at its file's default optical size at every size, while Flutter draws an unset `opsz` at 12. A family without an `opsz` line sets no variation.

Every style sets `height` to the ratio of its family's `height` line and `letterSpacing: 0`, because pen.dev draws text at the font's own line height with no letter spacing, and Flutter does not when the style leaves them unset: `MaterialApp` runs `ThemeData.localize`, which merges Material's text geometry under the text theme, `height` 1.43 and `letterSpacing` 0.25 on `bodyMedium`, 1.5 and 0.5 on `bodyLarge`, whether the theme went in through the constructor or `copyWith`, and a `Text` with its own style inherits the two from the `DefaultTextStyle`. On the first demo screen that made every text taller and wider than the design and every row sit lower. A family without a `height` line sets the ratio of its own metrics, ascender minus descender plus line gap over the units per em, read from its file.

```dart
class AppTypography extends ThemeExtension<AppTypography> {
  const AppTypography({required this.display, /* ... */});

  // The height lines of fetch-fonts.sh: the fonts' own line heights, as pen.dev draws them.
  static const _frauncesHeight = 1.233;
  static const _interHeight = 1.21;

  static const standard = AppTypography(
    display: TextStyle(fontFamily: 'Fraunces', fontSize: 36, fontWeight: FontWeight.w600, height: _frauncesHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 9)]),
    headline: TextStyle(fontFamily: 'Fraunces', fontSize: 28, fontWeight: FontWeight.w600, height: _frauncesHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 9)]),
    title: TextStyle(fontFamily: 'Fraunces', fontSize: 20, fontWeight: FontWeight.w600, height: _frauncesHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 9)]),
    label: TextStyle(fontFamily: 'Fraunces', fontSize: 14, fontWeight: FontWeight.w600, height: _frauncesHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 9)]),
    body: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w400, height: _interHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 14)]),
    bodyStrong: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600, height: _interHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 14)]),
    caption: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w400, height: _interHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 14)]),
    captionStrong: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, height: _interHeight, letterSpacing: 0, fontVariations: [FontVariation('opsz', 14)]),
  );
  // the fields, copyWith and lerp
}
```

### The theme

```dart
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _theme(AppColors.light, Brightness.light);

  static ThemeData dark() => _theme(AppColors.dark, Brightness.dark);

  static ThemeData _theme(AppColors colors, Brightness brightness) {
    const typography = AppTypography.standard;
    final textTheme = TextTheme(
      displaySmall: typography.display,
      headlineSmall: typography.headline,
      titleLarge: typography.title,
      labelLarge: typography.label,
      bodyLarge: typography.body,
      bodyMedium: typography.body,
      bodySmall: typography.caption,
    ).apply(bodyColor: colors.foreground, displayColor: colors.foreground);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: colors.primary,
        onPrimary: colors.primaryForeground,
        secondary: colors.secondary,
        onSecondary: colors.secondaryForeground,
        tertiary: colors.accent,
        onTertiary: colors.accentForeground,
        error: colors.destructive,
        onError: colors.destructiveForeground,
        surface: colors.background,
        onSurface: colors.foreground,
        surfaceContainer: colors.card,
        surfaceContainerHighest: colors.muted,
        onSurfaceVariant: colors.mutedForeground,
        outline: colors.border,
      ),
      scaffoldBackgroundColor: colors.background,
      fontFamily: 'Inter',
      textTheme: textTheme,
      extensions: [colors, AppSpacing.standard, AppRadius.standard, typography],
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  AppSpacing get spacing => Theme.of(this).extension<AppSpacing>()!;
  AppRadius get radius => Theme.of(this).extension<AppRadius>()!;
  AppTypography get typography => Theme.of(this).extension<AppTypography>()!;
}
```

`fontFamily` is the body family. A token the color scheme has no slot for, such as `secondary` when the tokens lack it, is left out of the scheme and stays in `AppColors`. The widgets read every value through the extension: `context.colors.card`, `context.spacing.l`, `context.radius.l`, `context.typography.title`. The app sets `theme: AppTheme.light()`, `darkTheme: AppTheme.dark()` and `themeMode: ThemeMode.system`, so both modes of the design ship.

## The design map

When `lib/theme/app_theme.dart` is written, record the theme in `.widgettino/design-map.yaml` as `SKILL.md` says: a top-level `theme` entry with `dart`, the path of `app_theme.dart`, and `last_synced`, the hash of the tokens the theme was written from, which a script prints. A theme that existed before this run gets no entry and keeps the one it has.
