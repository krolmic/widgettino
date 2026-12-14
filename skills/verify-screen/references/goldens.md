# The golden infrastructure

The three files verify-screen writes into the user project when they are absent, so every widget test and every golden renders the same text and icons on every machine, on the surface the design's frames have. The files belong to the project and carry no Widgettino name.

## `dart_test.yaml`

Declares the `golden` tag, so `flutter test --tags golden` and `--exclude-tags golden` run without a warning. CI excludes the tag, because font rendering differs between platforms; the goldens run locally.

```yaml
tags:
  golden:
    description: Golden image tests, run locally with --update-goldens and excluded in CI.
```

When the file exists with other tags, add `golden:` with its description under `tags:` and keep the rest.

## `test/flutter_test_config.dart`

`flutter test` runs `testExecutable` for every test file under `test/`. It loads every font family of `FontManifest.json` with `FontLoader`, the bundled families and `MaterialIcons`, which a widget test draws as boxes otherwise, and sets the surface for every test to 390×844 logical pixels at device pixel ratio 2, the size of the design's frames. A test that needs another surface sets `tester.view.physicalSize` itself.

```dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The logical size of every test surface: the size of the design's screens.
const surfaceSize = Size(390, 844);

/// The device pixel ratio of every test surface, and of the goldens.
const surfacePixelRatio = 2.0;

/// Runs before every test file: loads the bundled fonts, so text and icons
/// render as in the app, and fixes the test surface.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  await _loadFonts();
  setUp(() {
    final view = binding.platformDispatcher.implicitView!;
    view.physicalSize = surfaceSize * surfacePixelRatio;
    view.devicePixelRatio = surfacePixelRatio;
  });
  await testMain();
}

/// Loads every font family of FontManifest.json: the app's families and
/// MaterialIcons, which tests draw as boxes otherwise.
Future<void> _loadFonts() async {
  final manifest = await rootBundle.loadString('FontManifest.json');
  for (final family in (json.decode(
    manifest,
  ) as List<dynamic>).cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font
        in (family['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}
```

## `test/goldens/<screen>_golden_test.dart`

One test per state of the design map, in that order, each named after its state. Every test pumps the View with the state object inside a `RepaintBoundary`, in the light theme, because the frames are drawn in the light mode, and without the debug banner, then captures the boundary at the surface's pixel ratio and compares it with `test/goldens/<screen>/<state>.png`. Flutter's own capture of a finder writes the golden at 1x whatever the pixel ratio, so the test captures the image itself. `pump()` once, never `pumpAndSettle()`, which waits forever on a state that animates, such as a spinner or an animated illustration. The test clock stands still after that `pump()`, so a state that plays an animation shows its first frame, the still that its design frame shows, and the golden is the same on every run.

Each state is built as the view test builds it, with the same values. For `habits_list`:

```dart
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:widgettino_demo/features/habits/application/habits_list_state.dart';
import 'package:widgettino_demo/features/habits/data/fake_habit_repository.dart';
import 'package:widgettino_demo/features/habits/presentation/habits_list_view.dart';
import 'package:widgettino_demo/theme/theme.dart';

void main() {
  final date = DateTime(2026, 11, 2);

  /// Renders the view with [state] in the light theme and compares it with
  /// habits_list/<name>.png, captured at the surface's pixel ratio.
  Future<void> expectGolden(
    WidgetTester tester,
    HabitsListState state,
    String name,
  ) async {
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          home: HabitsListView(state: state),
        ),
      ),
    );
    await tester.pump();
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await expectLater(
      render.toImage(pixelRatio: tester.view.devicePixelRatio),
      matchesGoldenFile('habits_list/$name.png'),
    );
  }

  testWidgets('loading', (tester) async {
    await expectGolden(tester, const HabitsListLoading(), 'loading');
  });

  testWidgets('empty', (tester) async {
    await expectGolden(tester, HabitsListEmpty(date: date), 'empty');
  });

  testWidgets('filled', (tester) async {
    await expectGolden(
      tester,
      HabitsListLoaded(date: date, habits: FakeHabitRepository.sampleHabits),
      'filled',
    );
  });

  testWidgets('error', (tester) async {
    await expectGolden(
      tester,
      HabitsListError(date: date, message: "Couldn't load your habits"),
      'error',
    );
  });
}
```

The package name in the imports is `name` from `pubspec.yaml`. The golden path is relative to the test file, so `test/goldens/<screen>_golden_test.dart` writes `test/goldens/<screen>/<state>.png`.

## Verified on Nov 6, 2026

Flutter 3.47.6 on macOS, on the Flutteria demo: the four goldens of `habits_list` rendered in 2.6 s at 780×1688 with Fraunces, Inter and Material icons drawn, a second `--update-goldens` run wrote the same bytes, and the twelve widget tests of the project passed on the 390×844 surface. The export of the same frames from Pen.app 1.2.22 was 780×1688 too.
