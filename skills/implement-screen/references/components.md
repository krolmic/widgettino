# The components

How a reusable component of the design becomes a widget under `lib/shared/widgets/`. implement-screen follows this for each component a screen uses whose file is missing, and the components phase of implement for every component in the design. One file per component, named after its Dart class in snake_case: the `dart` of the `@component` annotation, such as `AppListTile` in `app_list_tile.dart`. The icon resolver below is written with the first component.

## Read the component

The `--tree` of the component's node, as `SKILL.md` runs it, prints the root with its `@component <id> <dart>` annotation and every part with its properties. The widget mirrors it:

| In the tree | In the widget |
| --- | --- |
| The root frame's `layout`, `padding`, `gap`, `justifyContent`, `alignItems`, `fill`, `stroke`, `cornerRadius`, `width`, `height` | The widget's container: a `Row` or `Column` in a `DecoratedBox` or `Container`, with the tokens from the theme (`$--space-l` is `context.spacing.l`, `$--card` is `context.colors.card`, `$--radius-l` is `context.radius.l`) |
| A part that the screens' instances override with `content` | A `String` argument, required when every instance sets it, else with the component's text as default |
| A part that instances override with `icon` | An icon argument, `IconData`, or `String` with the design's icon name resolved through `appIcon`, see below |
| A part that instances hide with `enabled: false`, or show with `enabled: true` when the component hides it | An optional argument: `null` leaves the part out |
| A part that an instance replaces with a node of its own, such as a list tile's `Trailing` | A `Widget?` slot named after the part, with the component's own part as the default |
| A frame of 48×48 or larger that carries an `@action` in some instance | A `VoidCallback?` named `on<Event>`, or `onTap` for the root, rendered with `InkWell` or `GestureDetector` |
| A text's `fontFamily`, `fontSize`, `fontWeight`, `fill` | `context.typography.<size>` with `color: context.colors.<fill>`; the heavier body weight is `bodyStrong` |
| `width=fill_container` on the root | `expanded` or the parent's `SizedBox(width: double.infinity)`, as the screen uses it |

Every touch target stays at least 48 logical pixels in both directions, as the brief's constraints say. A component carries no behavior of its own: callbacks go up, and the Page decides what they do.

## The six base components

The design system creates these six. Where the design has more, read them the same way.

| `id` | `dart` | Arguments | Renders |
| --- | --- | --- | --- |
| `button` | `AppButton` | `label`, `icon` (optional), `onPressed`, `expanded` (default `false`) | 48 high, the root's fill, radius and padding, the icon at 20 when given, the label in `label` style on `primaryForeground` |
| `text_input` | `AppTextField` | `label`, `value` or `controller`, `hint`, `helper`, `errorText`, `onChanged` | The label in `label` style, the 48-high field with the `card` fill, a 1 px `border` stroke and the radius, the value in `body` style, the helper in `caption`; with `errorText`, the stroke and helper take `destructive`, as the `invalid` frame shows |
| `card` | `AppCard` | `title` (optional `String`), `child` (optional `Widget`, the `Body` slot) | The root's fill, radius, padding and gap, the title in `title` style, then the child or the body text |
| `app_bar` | `AppTopBar` | `title`, `leading` (`Widget?`), `trailing` (`Widget?`), `onBack` (when set and `leading` is null, a 48×48 back button) | A `PreferredSizeWidget` 64 high with the `background` fill, `[0, xs]` padding and the `xs` gap: leading, the title in `title` style filling the width, trailing, inside a `SafeArea(bottom: false)`, because the frames draw no status bar and the Scaffold adds the top inset to the bar's height |
| `list_tile` | `AppListTile` | `icon`, `title`, `subtitle`, `trailing` (`Widget?`, a 48×48 chevron by default), `onTap` | 72 high with the `card` fill, radius and `[0, l]` padding: a 40×40 `muted` circle with the icon at 20 in `primary`, the title in `bodyStrong` and the subtitle in `caption` on `mutedForeground`, the trailing |
| `empty_state` | `AppEmptyState` | `icon`, `title`, `body`, `actionLabel`, `actionIcon`, `onAction`, and `illustration` (`Widget?`) when the design map lists animations | Centered: a 72×72 `muted` circle with the icon at 32 in `primary`, or the `illustration` in its place when given, the title in `title`, the body in `body` on `mutedForeground`, both centered, and an `AppButton` when `actionLabel` is given |

The exact sizes, fills and paddings come from the tree, not from this table, which only names the arguments.

## Icons

The design draws lucide icons, and pen.dev draws them as glyphs of the lucide icon font. The app bundles the same font, so it draws the design's own glyphs, and the goldens render them because the test config loads every family of `FontManifest.json`. `SKILL.md` runs the icon script before the first component, which saves the font and its license under `assets/fonts/lucide/` and prints `icon<TAB><name><TAB><codepoint>` for every lucide icon of the design file, all screens included.

1. Declare the font in `pubspec.yaml`, next to the text families, adding only what is missing:

   ```yaml
   flutter:
     assets:
       - assets/fonts/lucide/LICENSE
     fonts:
       - family: Lucide
         fonts:
           - asset: assets/fonts/lucide/lucide.ttf
   ```

2. Add `('Lucide', 'assets/fonts/lucide/LICENSE')` to the list in `lib/theme/fonts.dart`.
3. Write `lib/shared/widgets/app_icons.dart`, one case per `icon` line, in its order:

   ```dart
   import 'package:flutter/material.dart';

   /// The glyph that stands for an icon name of the design.
   IconData appIcon(String name) => switch (name) {
     'plus' => const IconData(0xe13d, fontFamily: 'Lucide'),
     'sprout' => const IconData(0xe1eb, fontFamily: 'Lucide'),
     _ => Icons.circle_outlined,
   };
   ```

   Every case is a `const IconData`, so a release build can tree-shake the font. A widget draws an icon as `Icon(appIcon(name), size: <the icon's width>, color: <its fill>)`.

A `missing<TAB><library><TAB><name>` line names an icon the font cannot draw: one of another library, one bound to a variable, or a name the font lacks. Resolve it to the closest outlined Material icon and record that under `Assumptions:`. When the script exits 3, write every case that way, declare nothing, and say so under Skipped and in the result; the verify judgment then names each glyph that differs.

When `app_icons.dart` exists, keep its cases and add one for each `icon` line it lacks. A case that resolves a name of an `icon` line to a Material icon is replaced with the glyph. Entities keep the design's icon name as a `String`, so the domain has no Flutter import, and the widgets resolve it.

## Animations

`animations:` in `.widgettino/design-map.yaml` lists the animations the animate command drew, each with its `id`, the `places` that show it as `<screen_id>.<state>`, its `light` and `dark` file and `play`, `loop` or `once`. When it lists none, skip this part: the app gets no package and no widget for animations. Otherwise the app plays each animation in its places, the dark file in dark mode, and holds the first frame when the device asks for reduced motion. `SKILL.md` adds the `lottie` package first. Then, adding only what is missing:

1. Declare both files of every animation in `pubspec.yaml`, under `assets:` next to the font licenses. The animate command wrote the files; never change or regenerate them:

   ```yaml
   flutter:
     assets:
       - assets/animations/habits_list_empty.json
       - assets/animations/habits_list_empty_dark.json
   ```

2. Write `lib/shared/widgets/app_animation.dart`:

   ```dart
   import 'package:flutter/material.dart';
   import 'package:lottie/lottie.dart';

   /// An animated illustration from assets/animations/. It takes the dark file
   /// in a dark theme, and holds its first frame when the device asks for
   /// reduced motion.
   class AppAnimation extends StatelessWidget {
     const AppAnimation(this.name, {super.key, this.loop = true, this.size = 200});

     /// The animation's file name without `.json`, such as `habits_list_empty`.
     final String name;

     /// Whether the animation repeats. Otherwise it plays once and rests.
     final bool loop;

     /// The width and the height, in logical pixels.
     final double size;

     @override
     Widget build(BuildContext context) {
       final mode = Theme.of(context).brightness == Brightness.dark ? '_dark' : '';
       return Lottie.asset(
         'assets/animations/$name$mode.json',
         width: size,
         height: size,
         animate: !MediaQuery.disableAnimationsOf(context),
         repeat: loop,
       );
     }
   }
   ```

   An animation ends on its first frame, so one that plays once rests on the picture it started with.
3. Give `AppEmptyState` the argument `illustration`, a `Widget?` it draws instead of the circle with the icon. When the file exists without the argument, add it and keep everything else.
4. Write `test/shared/widgets/app_animation_test.dart`, with the first animation of the design map as `<id>`. The test clock stands still between pumps, so the tests ask whether an animation is running instead of waiting for one:

   ```dart
   import 'package:flutter/material.dart';
   import 'package:flutter_test/flutter_test.dart';
   import 'package:widgettino_demo/shared/widgets/app_animation.dart';
   import 'package:widgettino_demo/theme/theme.dart';
   import 'package:lottie/lottie.dart';

   void main() {
     Future<void> pump(
       WidgetTester tester, {
       ThemeData? theme,
       bool loop = true,
     }) async {
       await tester.pumpWidget(
         MaterialApp(
           theme: theme ?? AppTheme.light(),
           home: Center(child: AppAnimation('<id>', loop: loop)),
         ),
       );
       await tester.pump();
     }

     String asset(WidgetTester tester) {
       final lottie = tester.widget<LottieBuilder>(find.byType(LottieBuilder));
       return (lottie.lottie as AssetLottie).assetName;
     }

     testWidgets('plays the light file in a light theme', (tester) async {
       await pump(tester);

       expect(asset(tester), 'assets/animations/<id>.json');
       expect(tester.getSize(find.byType(AppAnimation)), const Size(200, 200));
       expect(tester.hasRunningAnimations, isTrue);
     });

     testWidgets('plays the dark file in a dark theme', (tester) async {
       await pump(tester, theme: AppTheme.dark());

       expect(asset(tester), 'assets/animations/<id>_dark.json');
       expect(tester.hasRunningAnimations, isTrue);
     });

     testWidgets('a loop keeps playing', (tester) async {
       await pump(tester);
       await tester.pump(const Duration(seconds: 10));

       expect(tester.hasRunningAnimations, isTrue);
     });

     testWidgets('an animation that does not loop plays once and rests', (
       tester,
     ) async {
       await pump(tester, loop: false);
       expect(tester.hasRunningAnimations, isTrue);

       await tester.pump(const Duration(seconds: 10));
       await tester.pump();
       expect(tester.hasRunningAnimations, isFalse);
     });

     testWidgets('holds the first frame when the device asks for reduced motion', (
       tester,
     ) async {
       tester.platformDispatcher.accessibilityFeaturesTestValue =
           const FakeAccessibilityFeatures(disableAnimations: true);
       addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
       await pump(tester);

       expect(find.byType(LottieBuilder), findsOneWidget);
       expect(tester.hasRunningAnimations, isFalse);
     });
   }
   ```

   The package name in the imports is `name` from `pubspec.yaml`.

A screen passes the animation to the states that are its places, as the screen reference says.

## Register

Each generated component gets an item in `components:` of `.widgettino/design-map.yaml`, as `SKILL.md` says: its `id`, its `pen_node`, the node id of the component in the design, and its `dart` path.
