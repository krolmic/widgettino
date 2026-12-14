# Bloc profile

The architecture that `implement` and `implement-screen` follow when `.widgettino/config.yaml` sets `architecture: bloc`: `flutter_bloc` with Cubits, sealed state classes, presentational views that take the state object, repository interfaces with one shared fake per interface, and `go_router`. For the fundamentals, follow Flutter's architecture guidance at https://docs.flutter.dev/app-architecture and the bloc library's documentation at https://bloclibrary.dev. This page fixes only what the generated code must agree on, so that every screen, test and later command finds the same names in the same places.

## Packages

| Package | Section of `pubspec.yaml` | For |
| --- | --- | --- |
| `flutter_bloc` | `dependencies` | `Cubit`, `BlocProvider`, `BlocBuilder`, `RepositoryProvider` |
| `go_router` | `dependencies` | The routes and the navigation the design annotates |
| `bloc_test` | `dev_dependencies` | Cubit tests, where a Cubit does more than load |
| `flutter_lints` | `dev_dependencies` | The analyzer rules the Flutter scaffold includes |
| `lottie` | `dependencies` | The animations of the design map, only when it lists any |

Nothing else: no code generation, no `equatable`, no `google_fonts`. State classes override `==` and `hashCode` by hand where a test compares them.

## Layout

```text
lib/
  main.dart                              runs App and registers the font licenses
  app/app.dart                           App: the shared repositories, the theme, MaterialApp.router
  app/router.dart                        appRouter: one GoRoute per screen, by the design's routes
  theme/                                 the theme generated from .widgettino/tokens.json
  shared/widgets/<class>.dart            one file per design component, named after its Dart class: app_button.dart
  shared/widgets/app_animation.dart      plays an animation of the design map, when it lists any
  features/<feature>/
    domain/                              entities and repository interfaces, no Flutter imports
    data/                                Fake<Name>Repository, one per interface
    application/<screen>_cubit.dart      the Cubit
    application/<screen>_state.dart      the sealed state class
    presentation/<screen>_page.dart      the Page: provides the Cubit, wires the View
    presentation/<screen>_view.dart      the View: renders one state object
test/features/<feature>/presentation/<screen>_view_test.dart   one widget test per state
```

The feature is the first route segment every screen shares, such as `habits` for `/habits`, `/habits/:id` and `/habits/new`. A screen's files take the screen id from the design, in snake_case: `habits_list_view.dart`, `habits_list_cubit.dart`.

## Naming

| Thing | Name | Example for the screen `habits_list` |
| --- | --- | --- |
| View | `<Screen>View` | `HabitsListView` |
| Page | `<Screen>Page` | `HabitsListPage` |
| Cubit | `<Screen>Cubit` | `HabitsListCubit` |
| State | `<Screen>State`, sealed, with one final subclass per state | `HabitsListState`, `HabitsListLoaded` |
| Entity | The noun from the brief, singular | `Habit` |
| Repository interface | `<Name>Repository` in `domain/` | `HabitRepository` |
| Fake | `Fake<Name>Repository` in `data/` | `FakeHabitRepository` |
| Cubit method for a `widgettino.action` event | The event in lowerCamelCase | `RetryPressed` → `retryPressed()` |
| View callback for an event | `on<Event>` | `onRetryPressed`, `onHabitTapped` |
| Route name | The screen id | `habits_list` |

`<Screen>` is the screen id in PascalCase. A Cubit's methods take the event names from the design's `widgettino.action` annotations, so the annotation, the View's callback and the Cubit agree. Use a Bloc with event classes instead of a Cubit only when the events carry payloads that several handlers share; the demo's screens use Cubits.

## State classes

One sealed class per screen, in `application/<screen>_state.dart`, with a final subclass per state of the design, each holding what its View needs and nothing else:

| Design state | Subclass | Holds |
| --- | --- | --- |
| `loading` | `<Screen>Loading` | Nothing |
| `empty` | `<Screen>Empty` | Nothing, or what the empty state shows, such as today's date |
| `filled`, `default` | `<Screen>Loaded` | The entities the screen shows |
| `error` | `<Screen>Error` | A `message` |
| Another state, such as `invalid` | `<Screen><State>`, such as `HabitCreateInvalid` | The `Loaded` fields plus what the state adds, such as the field errors |

A form screen's `default` state holds the form's values and `Loaded` is still its name. Every subclass has a `const` constructor and is immutable.

## Views and Pages

- `<Screen>View` is a `StatelessWidget` with `final <Screen>State state` and one callback per event of the design's `widgettino.action` annotations (`VoidCallback? onRetryPressed`, `ValueChanged<Habit>? onHabitTapped`). It renders every subclass of the state in one `switch` and never reads a Cubit, a repository or the router, so a test and a golden pump it with a state object and nothing else.
- `<Screen>Page` is a `StatelessWidget` that provides the Cubit (`BlocProvider(create: (context) => <Screen>Cubit(context.read<HabitRepository>())..load())`), builds the View from the Cubit's state with `BlocBuilder`, and wires every callback: a `custom` event to the Cubit's method, `navigate`, `back` and `submit` to the router (`context.push`, `context.pop`, `context.go`) and, where the design says so, to the Cubit as well.
- The route of a screen is registered in `app/router.dart` as `GoRoute(path: <route>, name: <screen id>, builder: (context, state) => <Screen>Page(...))`, with path parameters such as `:id` passed to the Page.

## Repositories and fakes

- The repository interface lives in `domain/` as an `abstract interface class` with `Future` methods and no Flutter imports. Entities are immutable classes with `const` constructors and a `copyWith`.
- `Fake<Name>Repository` in `data/` implements the interface in memory with the design's sample content and a `scenario` switch, `FakeScenario { loaded, empty, error, delay }` from `lib/shared/data/fake_scenario.dart`: `loaded` answers with the sample content, `empty` with no items, `error` throws an `Exception`, `delay` answers like `loaded` after two seconds. The app starts in the scenario that `--dart-define=FAKE_SCENARIO=<name>` names, else in `loaded`. Writes such as creating a habit or toggling a check-in change the fake's list, and reads return the changed list.
- `App` creates one instance of each fake and provides it with `RepositoryProvider` above the router, so every screen shares it: a habit created on one screen appears on the others. The real data layer replaces the fakes later without touching the screens.

## Tests

One widget test per design state, in `test/features/<feature>/presentation/<screen>_view_test.dart`, that pumps the View with the state object directly and expects what the design shows:

```dart
testWidgets('filled shows the habits', (tester) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: HabitsListView(state: HabitsListLoaded(habits: FakeHabitRepository.sampleHabits)),
  ));
  expect(find.text('Drink water'), findsOneWidget);
  expect(find.text('12-day streak'), findsOneWidget);
});
```

The sample content comes from the fake, so the fake, the test and the golden that `verify-screen` renders agree with the design. Cubit tests use `bloc_test` with the fake in the `error` and `empty` scenarios. Goldens are tagged `golden` and run locally only.
