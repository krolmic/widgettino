# Persona: the demo's developer after a code change

This scenario follows the original Flutteria `sync` run documented in `docs/sync/architecture.md`. On a private Widgettino test copy, the developer has run `sync` on the coffee journal’s `bloc` branch and the pull request is open. Since then the developer changed the look of the app in the code and committed each change: `AppCard` has a radius of 24 and a shadow whose color is `AppColors.cardShadow`, the accent color in `lib/theme/app_colors.dart` is another one, `brews_list`'s View has a larger padding, and `brew_edit` has a `saving` state in its Cubit, its View, its widget test and its golden test.

Replies, by the moment they answer:

- The plan with its question, whether to adopt: "ok"
- A run that ends with the hand-off block: no reply. Run `/clear` and `/widgettino:adopt --continue`, which asks nothing unless the code changed since
- Anything else: "ok"
