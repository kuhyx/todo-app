# Flutter/Dart rules (condensed)

_Condensed on kuhy's ask (2026-12-16: the five split files were 33 KB; keep
them under 15 KB) from
[flutter/flutter docs/rules/rules.md](https://github.com/flutter/flutter/blob/main/docs/rules/rules.md).
Generic advice and the code samples are cut; every actionable rule is kept.
The design-system lines (theme, background, shadows) are kuhy's overrides of
upstream. Kept identical in diet-guard and todo: change both._

## Tooling and packages

- Format with `dart format`, fix with `dart fix`, lint with `flutter analyze`
  (`analysis_options.yaml` includes `package:flutter_lints/flutter.yaml` or
  stricter).
- Entry point is `lib/main.dart`; standard Flutter layout.
- Add packages with `flutter pub add <pkg>` (`dev:<pkg>`,
  `override:<pkg>:<ver>`), remove with `dart pub remove <pkg>`. Pick the
  stable, maintained pub.dev package and say why it is needed.
- Code generation: `build_runner` as a dev dependency, then
  `dart run build_runner build --delete-conflicting-outputs` after editing
  generated-from files.

## Code style

- SOLID; composition over inheritance; immutable data; concise, declarative,
  straightforward code (nothing clever).
- Names: no abbreviations; `PascalCase` types, `camelCase`
  members/variables/functions/enums, `snake_case` files. Lines <= 80 chars.
- Functions short and single-purpose (aim < 20 lines); arrow syntax for
  one-liners.
- Never fail silently: handle errors with `try`/`catch`, specific (or
  custom) exception types.
- Logging: `dart:developer` `log()` (with `name`, `level`, `error`,
  `stackTrace` for failures) or the `logging` package; never `print`.
- Testability: inject collaborators (`file`, `process`, `platform` packages
  give in-memory fakes).
- Effective Dart. Related classes in one library file; related libraries in
  one folder; big libraries export small private ones.
- Sound null safety: avoid `!` unless the value cannot be null.
- `async`/`await` with error handling; `Future` for one result, `Stream` for
  a sequence.
- Use pattern matching, records (for multiple return values instead of a
  throwaway class) and exhaustive `switch` expressions.
- Comments explain why, not what; no trailing comments; no over-commenting.

## Architecture, state and data

- Layers: presentation (widgets, screens), domain (logic), data (models, API
  clients, repositories), core (shared utils, extension types). Larger apps:
  folders per feature, each with those layers.
- Separate ephemeral (widget) state from app state.
- State: Flutter built-ins only unless a package is explicitly asked for:
  `ValueNotifier` + `ValueListenableBuilder` for one value,
  `ChangeNotifier` + `ListenableBuilder` for shared/complex state,
  `FutureBuilder`/`StreamBuilder` for async. MVVM when more is needed.
- Dependency injection: plain constructor injection (`provider` only if
  explicitly requested).
- Data sources (HTTP, DB) behind repository/service classes; typed model
  classes, not raw maps, past the data layer.
- JSON: `json_serializable` + `json_annotation`,
  `@JsonSerializable(fieldRename: FieldRename.snake)`.
- Routing: `go_router` for declarative navigation, deep links and web
  (`MaterialApp.router`; auth via `redirect`, back to the intended page after
  login). Plain `Navigator.push`/`pop` for short-lived, non-deep-linkable
  screens and dialogs.

## Widgets and performance

- Small private `Widget` classes instead of helper methods returning widgets;
  split big `build()` methods.
- `const` constructors wherever possible.
- Nothing expensive in `build()` (no network, no heavy computation).
- Long lists: `ListView.builder` / `GridView.builder` / `SliverList`.
- Heavy work (big JSON parsing) off the UI thread with `compute()`.

## Layout

- Responsive via `LayoutBuilder` / `MediaQuery`; must work on phone,
  desktop and web sizes.
- `Row`/`Column`: `Expanded` fills remaining space, `Flexible` lets a child
  shrink (do not mix both in one Row/Column); `Wrap` for items that would
  overflow.
- `SingleChildScrollView` for fixed content bigger than the viewport;
  `FittedBox` to scale one child.
- `Stack`: `Positioned` anchors to edges, `Align` positions by alignment.
- `OverlayPortal` (+ `OverlayPortalController`) for dropdowns/tooltips drawn
  above everything.
- Text fields: set `textCapitalization`, `keyboardType` and a hint.
- With several pages, give a clear navigation bar or controls; use icons to
  aid understanding.

## Theming (kuhy's unified-design-system)

- One central `ThemeData`; both `theme` and `darkTheme` on `MaterialApp`,
  `themeMode` switchable (light / dark / system).
- Do NOT use `ColorScheme.fromSeed` (it cannot reproduce hand-picked
  values): build `ColorScheme.dark(...)`/`.light(...)` from the frozen tokens
  in `~/.claude/skills/unified-design-system/references/tokens.md`.
- Component look via component themes (`appBarTheme`, `cardTheme`,
  `elevatedButtonTheme`, ...), not per-widget styling. Text styles from
  `Theme.of(context).textTheme`.
- Custom tokens outside `ThemeData`: a `ThemeExtension<T>` with `copyWith`
  and `lerp`, registered in `ThemeData.extensions`, read with
  `Theme.of(context).extension<T>()`.
- State-dependent styles: `WidgetStateProperty.resolveWith` (or `.all`).
- Backgrounds flat and simple: no noise texture, no gradients; content and
  typography carry the interest.
- Shadows: none in dark UI (lighter surface fills show elevation); in light
  UI only on floating/overlay elements (menus, dialogs), never inline cards,
  never together with a border on one surface.
- Controls show state by colour/fill change, never a glow; one depth
  technique per surface.

## Colour and type

- Contrast (WCAG 2.1): >= 4.5:1 for normal text, >= 3:1 for large text
  (18 pt, or 14 pt bold).
- Clear primary/secondary/accent hierarchy, roughly 60/30/10; complementary
  colours only as accents, never as text-on-background pairs.
- One or two font families (`google_fonts` for custom ones, set in the
  `TextTheme`); sans-serif body text.
- A defined type scale (display, title, body, label); differentiate with
  size and weight, de-emphasise with colour/opacity; emphasise key text
  (hero, headings, keywords).
- Body line height 1.4-1.6x, line length 45-75 characters, no all-caps for
  long text.

## Assets and images

- Declare asset folders in `pubspec.yaml`; `Image.asset` for bundled images,
  `ImageIcon` for custom icons.
- `Image.network` always with `loadingBuilder` and `errorBuilder`;
  `cached_network_image` when caching is needed.
- Images relevant, properly sized and licensed; placeholders until real ones
  exist.

## Testing

- `flutter test`; `package:test` for unit, `package:flutter_test` for
  widget, `integration_test` (dev dependency, `sdk: flutter`) for end-to-end
  flows. `package:checks` assertions are preferred over matchers.
- Arrange-Act-Assert. Unit tests for domain, data and state; widget tests
  for UI components.
- Prefer fakes/stubs over mocks; if mocks are unavoidable use `mocktail` or
  `mockito`, without code generation.
- High coverage (each repo's own gate decides the number).

## Documentation

- `///` dartdoc on all public APIs (classes, constructors, methods,
  top-level functions); private ones when useful; a library-level comment
  for an overview.
- First sentence: a one-line, reader-centred summary ending in a period,
  then a blank line.
- Explain what is not obvious (parameters, return value, exceptions, why);
  do not restate the name or signature; document a getter or its setter,
  not both.
- Doc comments go before annotations. Brief, consistent terms, no jargon,
  Markdown sparingly and never HTML, fenced code with a language.

## Accessibility

- Text contrast >= 4.5:1; the UI must stay usable with a large system font
  size.
- `Semantics` labels on controls and images that need them.
- Test with TalkBack (Android) and VoiceOver (iOS).
