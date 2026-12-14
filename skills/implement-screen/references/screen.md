# The screen's files

The files implement-screen writes for one screen, per the Bloc profile, with `habits_list` of the demo as the example. `<Screen>` is the screen id in PascalCase, `<screen>` the id itself, and `<feature>` the feature from `design-status.py`. Every file is formatted with `dart format` before the checks.

## The state

`lib/features/<feature>/application/<screen>_state.dart`: one sealed class, one final subclass per state of `design-map.yaml`, with `const` constructors and `==` and `hashCode` where a test compares them.

```dart
sealed class HabitsListState {
  const HabitsListState();
}

final class HabitsListLoading extends HabitsListState {
  const HabitsListLoading();
}

final class HabitsListEmpty extends HabitsListState {
  const HabitsListEmpty({required this.date});

  final DateTime date;
}

final class HabitsListLoaded extends HabitsListState {
  const HabitsListLoaded({required this.date, required this.habits});

  final DateTime date;
  final List<Habit> habits;

  int get doneCount => habits.where((habit) => habit.doneToday).length;
}

final class HabitsListError extends HabitsListState {
  const HabitsListError({required this.date, required this.message});

  final DateTime date;
  final String message;
}
```

Each subclass holds what its frame shows: the date, because the `empty`, `filled` and `error` frames draw it; the habits; the error message, with the `error` frame's title as its default copy. A value computed from the entities, such as the done count, is a getter.

## The Cubit

`lib/features/<feature>/application/<screen>_cubit.dart`: takes the repositories it reads, and a clock when a frame shows today's date, so a test can fix it.

```dart
class HabitsListCubit extends Cubit<HabitsListState> {
  HabitsListCubit(this._habits, {DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(const HabitsListLoading());

  final HabitRepository _habits;
  final DateTime Function() _now;

  Future<void> load() async {
    emit(const HabitsListLoading());
    try {
      final habits = await _habits.getHabits();
      emit(habits.isEmpty
          ? HabitsListEmpty(date: _now())
          : HabitsListLoaded(date: _now(), habits: habits));
    } on Exception {
      emit(HabitsListError(date: _now(), message: "Couldn't load your habits"));
    }
  }

  Future<void> retryPressed() => load();

  Future<void> habitCheckToggled(Habit habit) async { /* toggle through the repository, then emit the new Loaded state */ }
}
```

One method per `custom` event of the frames, named after the event in lowerCamelCase. `load()` is called by the Page. Catch `Exception`, which the fake throws in its `error` scenario; a `StateError` for a missing id is a programming error and stays uncaught.

## The View

`lib/features/<feature>/presentation/<screen>_view.dart`: a `StatelessWidget` that takes the state and one callback per event, renders one `switch` over the state, and reads nothing else.

```dart
class HabitsListView extends StatelessWidget {
  const HabitsListView({
    super.key,
    required this.state,
    this.onAddHabitPressed,
    this.onHabitTapped,
    this.onHabitCheckToggled,
    this.onRetryPressed,
  });

  final HabitsListState state;
  final VoidCallback? onAddHabitPressed;
  final ValueChanged<Habit>? onHabitTapped;
  final ValueChanged<Habit>? onHabitCheckToggled;
  final VoidCallback? onRetryPressed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(title: 'Today', trailing: /* the 48×48 add button of the frames */),
      body: switch (state) {
        HabitsListLoading() => _Loading(),
        HabitsListEmpty(:final date) => _Empty(date: date, onAddHabitPressed: onAddHabitPressed),
        HabitsListLoaded(:final date, :final habits) => _Loaded(/* ... */),
        HabitsListError(:final date, :final message) => _Error(/* ... */),
      },
    );
  }
}
```

- The body of each case renders that state's frame, as its `--tree` shows: the `Content` wrapper's padding and gap, then each part in order. A list longer than the viewport scrolls (`ListView` or `SingleChildScrollView`); the golden shows its first viewport, as the frame does.
- The frames draw no status bar and no home indicator, so the device's insets are added around the designed layout, never inside it: the Scaffold's `body` is wrapped in `SafeArea(top: false)`, and the app bar keeps its own `SafeArea(bottom: false)`, as the components reference says. Goldens render no insets, so this changes nothing in the comparison.
- A skeleton of the `loading` frame is a `Container` with the `muted` fill and the frame's size and radius; no animation, so goldens are stable.
- Copy comes from the frames, character for character: the empty state's title and body, the error title and the retry label, the date in the format the frame shows (`DateFormat` is not available without `intl`; format with the weekday and month names in a small helper, as the frame spells them).
- A tap target is the frame that carries the `@action`, at its size: the 48×48 check button, the whole row for `HabitTapped`.
- A state that is a place of an animation, `<screen_id>.<state>` under `places` of an entry of `animations:` in the design map, plays it where the frame shows its still: the `--tree` line `frame Illustration | width=200 height=200 fill={"type":"image",…}` inside the `Empty state` instance. Pass `illustration: const AppAnimation('<animation id>')` to that state's `AppEmptyState`, with `loop: false` when the entry's `play` is `once`, and keep the state's other arguments. The app never loads the still's image: it is the animation's first frame. Every state that is no place stays as its frame shows it.

## The Page

`lib/features/<feature>/presentation/<screen>_page.dart`: provides the Cubit, calls `load()`, builds the View and wires every callback.

```dart
class HabitsListPage extends StatelessWidget {
  const HabitsListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => HabitsListCubit(context.read<HabitRepository>())..load(),
      child: BlocBuilder<HabitsListCubit, HabitsListState>(
        builder: (context, state) => HabitsListView(
          state: state,
          onAddHabitPressed: () => context.pushNamed('habit_create'),
          onHabitTapped: (habit) => context.pushNamed('habit_detail', pathParameters: {'id': habit.id}),
          onHabitCheckToggled: context.read<HabitsListCubit>().habitCheckToggled,
          onRetryPressed: context.read<HabitsListCubit>().retryPressed,
        ),
      ),
    );
  }
}
```

| `@action` | The callback does |
| --- | --- |
| `navigate <target>` | `context.pushNamed('<target screen id>')`, with `pathParameters` for a route with `:id`; `goNamed` when the target is the first screen |
| `back` | `context.pop()` |
| `submit <target>` | The Cubit's method, and on its success `context.goNamed('<target>')` through a `BlocListener`, or `pop()` without a target |
| `open_sheet <target>` | `showModalBottomSheet` with that screen's View |
| `custom` | The Cubit's method of the same name |

A target's Page that does not exist yet is still navigated to by name; its own run registers the route. A page with a path parameter takes it in its constructor, such as `HabitDetailPage(id: state.pathParameters['id']!)`.

## The route

`lib/app/router.dart` holds `appRouter`, a `GoRouter` with one `GoRoute` per screen, `path` from the design's route and `name` from the screen id. Add this screen's route; keep the others. A route with a literal segment, such as `/habits/new`, comes before a route with a parameter in the same position, such as `/habits/:id`, because go_router matches in order. The first screen of the brief, the one whose Entry points say "App start", is `initialLocation`.

```dart
final appRouter = GoRouter(
  initialLocation: '/habits',
  routes: [
    GoRoute(path: '/habits', name: 'habits_list', builder: (context, state) => const HabitsListPage()),
  ],
);
```

## The app shell

Written once, when `lib/app/app.dart` is missing:

| File | Holds |
| --- | --- |
| `lib/app/app.dart` | `App`: a `MultiRepositoryProvider` with one `RepositoryProvider` per repository interface, creating the fake with `scenario: FakeScenario.fromEnvironment`, around `MaterialApp.router(routerConfig: appRouter, theme: AppTheme.light(), darkTheme: AppTheme.dark(), themeMode: ThemeMode.system, title: <the brief's app name>)` |
| `lib/main.dart` | `registerFontLicenses()`, then `runApp(const App())`; replaces Flutter's template |
| `test/widget_test.dart` | Deleted with `rm`, not `git rm`, when it is Flutter's template smoke test, which counts the clicks of the counter that `main.dart` no longer has, so the commit stages the deletion with the task's other files; a test that is not the template is kept |

The scenario comes from the build, so every state can be shown on a device without editing code: `flutter run` starts with the sample content, and `flutter run --dart-define=FAKE_SCENARIO=empty`, `error` or `delay` starts in that scenario of every fake.

## The tests

`test/features/<feature>/presentation/<screen>_view_test.dart`: one `testWidgets` per state, pumping the View in a `MaterialApp` with the light theme and expecting the copy of that state's frame, from the fake's sample content for `filled` and `default`.

```dart
void main() {
  final date = DateTime(2026, 11, 2);

  Widget app(HabitsListState state) => MaterialApp(theme: AppTheme.light(), home: HabitsListView(state: state));

  testWidgets('loading shows the skeletons', (tester) async {
    await tester.pumpWidget(app(const HabitsListLoading()));
    expect(find.text('Today'), findsOneWidget);
    expect(find.byType(AppListTile), findsNothing);
  });

  testWidgets('filled shows the habits', (tester) async {
    await tester.pumpWidget(app(HabitsListLoaded(date: date, habits: FakeHabitRepository.sampleHabits)));
    expect(find.text('Monday, November 2'), findsOneWidget);
    expect(find.text('3 of 6 done'), findsOneWidget);
    for (final habit in FakeHabitRepository.sampleHabits) {
      expect(find.text(habit.name), findsOneWidget);
    }
  });
  // empty and error the same way, with the frames' copy
}
```

The date is the one the frames show, so the test and the golden that verify-screen renders agree with the design. A callback is tested by tapping its element and expecting the call, where the state has one.

A state that plays an animation is pumped with `pumpWidget`, and `pump()` where a test needs another frame, never with `pumpAndSettle()`, which waits forever on a loop. Its test also expects the animation, `find.byType(AppAnimation)`, and a state that is no place expects none.
