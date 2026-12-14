# The data contract

The entities, the repository interfaces and the shared fakes of a feature: the one part of the spec the frames do not show. implement-screen follows this when the feature has no contract, and the data contract phase of implement follows it as its first task. The contract comes from every screen of the feature, not only the one being built, so a habit created on one screen appears on the others and the interfaces do not grow screen by screen.

## Propose

Read, for every screen in `design-map.yaml`:

- The brief's Core flows and the screen's Purpose and Key content: what the user does and what each screen shows.
- The `--text` of the screen's `filled` or `default` frame: the sample content, which names the fields and their values.
- The `decisions` of the design map for the screen: what the frames show and why, such as which rows are done.

Then settle:

| Part | Rule |
| --- | --- |
| Entities | One class per noun the screens show, such as `Habit`, with one field per fact the frames show or a flow needs. A value drawn from an entity, such as "12-day streak", is a field (`currentStreak`); a value computed from several, such as "3 of 6 done", is not. Today's date is not a field: the Cubit takes a clock. The design's icon name is a `String` field |
| Field types | `String` ids, `int` counts, `bool` flags, `DateTime` dates at day precision, `Set<int>` weekdays 1 to 7 for repeat days, lists for histories |
| Repository interfaces | One per entity that screens read or write, with one method per thing a screen does: the list screen reads the list, the detail screen reads one by id, the create screen creates one, the check-in action toggles one. Each method is `Future` and returns the entity it changed |
| Sample content | The `filled` and `default` frames' content, parsed: "12-day streak" is `currentStreak: 12`, a check circle filled with the accent and a check icon is `doneToday: true`, a ring is `false`. Ids are the names in snake_case. Values another screen's frame adds for the same item, such as the best streak and the check-in days of the habit `habit_detail` shows, join that item. Items only one screen shows get plausible values from the brief for the other fields, named under Assumptions |

Show the proposal and ask once, in this shape, then end the turn and wait for the reply. Never write the contract before the reply, also when the session seems non-interactive: the reply is the next message. "ok" writes it; a change is applied and shown again; "stop" writes nothing and ends with `Skipped: implement-screen (the data contract was not confirmed)`:

```text
Data contract for <feature>:

Entities:
- Habit: id (String), name (String), icon (String, the design's icon name), currentStreak (int), bestStreak (int), doneToday (bool), repeatDays (Set<int>, 1 to 7; all seven for every day), checkIns (List<DateTime>, days)

Repositories:
- HabitRepository: getHabits() for habits_list; getHabit(id) for habit_detail; createHabit(name, icon, repeatDays) for habit_create; toggleCheckIn(id, day) for habits_list

Sample content: the six habits of habits_list/filled (Drink water 12, Read 10 pages 5 and Morning stretch 3 done; Meditate 8, Walk outside 2 and Journal one line 4 not done), with the best streak and the check-ins habit_detail shows for Read 10 pages.

Reply "ok" to write it, or say what to change.
```

## Write

| File | Holds |
| --- | --- |
| `lib/features/<feature>/domain/<entity>.dart` | The entity: an immutable class with a `const` constructor, `final` fields, `copyWith`, and `==` and `hashCode` over every field. No Flutter import |
| `lib/features/<feature>/domain/<name>_repository.dart` | `abstract interface class <Name>Repository` with the methods, each documented in one line |
| `lib/shared/data/fake_scenario.dart` | `enum FakeScenario { loaded, empty, error, delay }`, shared by every fake, with the scenario the app starts in, below |
| `lib/features/<feature>/data/fake_<name>_repository.dart` | `Fake<Name>Repository implements <Name>Repository`, below |

```dart
class FakeHabitRepository implements HabitRepository {
  FakeHabitRepository({this.scenario = FakeScenario.loaded, List<Habit>? habits})
      : _habits = List.of(habits ?? sampleHabits);

  /// The content the design shows.
  static const sampleHabits = [
    Habit(id: 'drink_water', name: 'Drink water', icon: 'droplet', currentStreak: 12, /* ... */),
    // one per item of the filled frame, in its order
  ];

  FakeScenario scenario;
  final List<Habit> _habits;

  @override
  Future<List<Habit>> getHabits() => _answer(() => List.unmodifiable(_habits));

  // one method per interface method, each through _answer

  Future<T> _answer<T>(T Function() result) async {
    switch (scenario) {
      case FakeScenario.loaded:
        return result();
      case FakeScenario.empty:
        _habits.clear();
        return result();
      case FakeScenario.error:
        throw Exception('The fake repository is in the error scenario');
      case FakeScenario.delay:
        await Future<void>.delayed(const Duration(seconds: 2));
        return result();
    }
  }
}
```

```dart
/// How a fake repository answers: with its sample content, with nothing,
/// with an error, or with its sample content after a delay.
enum FakeScenario {
  loaded,
  empty,
  error,
  delay;

  /// The scenario the app starts in: the one named by
  /// `--dart-define=FAKE_SCENARIO=<name>`, else [loaded].
  static FakeScenario get fromEnvironment =>
      values.asNameMap()[const String.fromEnvironment('FAKE_SCENARIO')] ??
      loaded;
}
```

- `loaded` answers from the list, `empty` empties it and answers, `error` throws an `Exception`, which the Cubits catch with `on Exception`, `delay` answers like `loaded` after two seconds, so the loading state shows in the running app.
- Writes change the list in place and return the changed entity, and reads return the changed list, so the screens share what happens.
- `sampleHabits` is the content of the `filled` or `default` frames as `--text` prints it, so the tests and the goldens expect the same values.
- The app creates one instance per interface in `App`, with `scenario: FakeScenario.fromEnvironment`, and provides it with `RepositoryProvider`; the screens read it with `context.read<HabitRepository>()`. A test passes the scenario it needs, so no test depends on the build's value.

## Extend

When the contract exists and a screen needs more, add the member, keep every existing one as it is, give the fake's sample content a value for it, and name the addition in the result. Never rename or remove what other screens use.
