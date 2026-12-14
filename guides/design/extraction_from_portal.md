# Extracting the date picker from Portal

**Status:** in progress. Portal #4764 and #4768 have merged, and the library holds the merged component. Dropdowns
use option B. Portal has not switched over yet.

## Context

`live_date_picker` was created to host Portal's date picker, but the component kept evolving inside Portal and this
repository fell behind. The Portal version now has:

- typing in any CLDR pattern (`Pattern`, a client side mask in `dateMask.js`);
- invalid text kept per bound and handed to the caller's form;
- range selection with hover previews, open ends and default times;
- quick times, `seconds`, `min`/`max`, a month and year panel and a timezone select;
- locale handling checked against every supported locale's presets.

This repository still holds an early version built on `ex_cldr`, with a `ClassUtils` class override system and none of
the above. Nothing in `lib/` is worth merging; the extraction replaces it.

## Goals

- Portal consumes the picker as a dependency, with behavior identical to the in-tree component at the time of the
  move.
- The picker builds, tests and releases on its own, with CI matching Portal's toolchain.
- The code is split into modules small enough to read and test on their own.

## Non-goals

- A general purpose picker for applications other than Portal. Portal is the only consumer; the design keeps that
  door open without paying for it up front.
- Theming beyond what Portal needs.
- Behavior changes during the move. Fixes land in Portal first, or after the move.

## Inventory of Portal ties

| Tie | Used for | Plan |
|---|---|---|
| `PortalWeb.Components.Dropdown`, `PortalWeb.Components.FloatingUI` | calendar panel, timezone select, month and year panel | a private panel component on `ExFloatingUI.floating/1`, see [Dropdowns](#dropdowns) |
| `Input`, `Labels.error` | hidden inputs, base input classes, error text | plain markup in the component |
| `Icons` | icons | `hero-*` class spans; consumers load the heroicons Tailwind plugin |
| `PhoenixSelect` | searchable timezone select | a `:timezone_select` slot, with a native `<select>` of `TzExtra` zones when it is empty |
| `Input.translate_error` | translating field errors | Portal's wrapper translates; the component only interpolates `%{...}` |
| `Portal.Account.UserPreferences`, `PortalCore.Localize` | `date_picker.ex` turns preferences into CLDR patterns | stays in Portal as a thin wrapper |
| `Localize` | formatting, month and AM/PM names, locale patterns | required dependency; the `ex_cldr` code path goes |
| `TzExtra` | timezone validation, timezone select options | dependency |
| `Portal.DateUtils` | one call | inline |
| `PortalCore.Gettext` | 27 strings | own Gettext backend with a `default.pot`; Portal has no translations of them to move |
| semantic Tailwind tokens | every class string | token contract, see [Styling](#styling) |

## Styling

The `ClassUtils` system (base, daisyUI and Tailwind variants per element, a `*_class` attr per element) is a large API
for consumers that do not exist, and is removed.

Proposed instead:

- Templates keep their class strings, written with Portal's semantic tokens: `bg-base-200`, `text-base-content/70`,
  `border-undertone-200`, `text-link`, `text-danger`, `primary-*` and so on. The picker uses about 20 distinct tokens.
- The README lists the tokens as the picker's contract, and the library ships a small CSS file with `@theme`
  defaults for an application that does not define them. Portal defines them already and skips the file.
- Consumers add an `@source` line for the dependency so Tailwind generates the classes.
- The range classes the hook paints (`first-date`, `last-date`, `date-in-range`) are styled by the library.

Light and dark mode keep working through the tokens, with no new attrs. A second consumer would define the tokens
rather than pass classes.

## Dropdowns

The picker opens three floating panels through Portal's `Dropdown`, which sits on Portal's `FloatingUI` component
(about 290 lines of Elixir) and `floating_ui.js` hook (about 570 lines). `thoroai/ex_floating_ui` is an earlier
extraction of the same code, about 990 lines in total, and has fallen behind Portal's copy the same way this
repository fell behind the picker.

What the picker needs from a dropdown:

- anchoring a panel to its trigger, with flipping near the viewport edge;
- click-away and Escape to close;
- `hide`, `show` and `toggle` events the picker's hook can dispatch;
- closing when focus leaves the picker (tab-away);
- a panel inside another panel (the month and year panel inside the calendar) without the inner one closing the
  outer.

### Option A: the picker owns a small popover

The picker's hook imports `@floating-ui/dom` and implements only the behaviors above, in roughly a couple of hundred
lines, with a minimal function component for the panel markup.

- No shared layer to keep in sync; the picker is self contained.
- Portal keeps its own `FloatingUI` and `Dropdown` untouched.
- A second floating implementation exists in the codebase family, and fixes to positioning behavior are not shared.

### Option B: extract `FloatingUI` and `Dropdown` into `ex_floating_ui`

`ex_floating_ui` is brought up to Portal's current `FloatingUI` and `Dropdown`, Portal moves onto it, and the picker
depends on it.

- One floating implementation, shared by Portal and the picker.
- A larger project: `ex_floating_ui` needs the same catch-up, module review and CI as this repository, and every
  Portal dropdown moves to the dependency.
- Without Portal itself moving onto `ex_floating_ui`, two copies drift again, which is how both libraries went stale.
- Releases couple: a dropdown change needs an `ex_floating_ui` release, then a picker release, then a Portal bump.

### Option C: the caller supplies the dropdown

The picker takes its panels' container through a slot or a component attr, and Portal passes its own `Dropdown`.

- No floating code in the picker at all.
- An awkward API: the picker's hook dispatches events into, and closes panels of, a component it does not own, and the
  nested panel case has to work through the caller's implementation.

### Decision

Option B, with Portal moving its own floating UI onto `ex_floating_ui`. Portal's `FloatingUI` becomes the library's
version as is (thoroai/ex_floating_ui#1). `Dropdown` stays in Portal: it is a styled menu written in Portal's classes,
and the picker only needs the floating layer under it. The picker renders its three panels through a private `panel`
component on `ExFloatingUI.floating/1` that reproduces `Dropdown`'s DOM.

`ex_floating_ui` encodes its configuration with Elixir's `JSON`, so consumers set `config :phoenix, :json_library,
JSON`.

## Module layout

The Portal component was three large files: `live_calendar_input.ex` (about 1000 lines), its template (about 460
lines) and `date_picker.ex` (about 330 lines). The split:

| Module | Responsibility |
|---|---|
| `LiveDatePicker` | the public function component: attrs, validation (including the format field checks), assigns |
| `LiveDatePicker.Component` | the LiveComponent: state, events, the form round trip, typed text, what the inputs show |
| `LiveDatePicker.Pattern` | CLDR pattern parts, the parse regex, the mask spec (moved as is) |
| `LiveDatePicker.Clock` | hour numberings (`h11`, `h12`, `h23`, `h24`) and conversion to `Time` |
| `LiveDatePicker.Calendar` | the day grid: weeks, selection classes, hover anchors, the month and year panel |
| `LiveDatePicker.TimePicker` | the time panel component and quick times |
| `LiveDatePicker.Gettext` | the library's Gettext backend |

A separate `Typing` module was planned but not split out: the typed-text checks read most of the component's
assigns and call its formatting helpers, so a module taking the whole assigns map would not be easier to test. The
JS is `date_mask.js` and `calendar_hook.js`.

Portal keeps `PortalWeb.Components.DatePicker` as a wrapper that maps `UserPreferences` to `date_format`,
`time_format` and `timezone`, and renders `LiveDatePicker.date_picker/1`.

## CI and releases

- GitHub Actions on the versions in `.tool-versions` (Elixir 1.19.5, OTP 28.3, matching Portal): a strict compile,
  the format check, `credo --strict`, `mix test`, Prettier and Vitest. Dialyzer runs locally only.
- The component tests moved with the code, against a test endpoint and Portal's test LiveView. The demo app takes over
  from Portal's throwaway `/dev/date-picker` playground, including the CLDR pattern and locale card.
- Tests specific to Portal (the preference mapping, the searchable timezone select) stay in Portal with the wrapper.
- Releases are git tags. Portal pins a tag, as it does for `{:ex_ark, github: "thoroai/ex_ark", tag: ...}`.

### Repository visibility

This repository and `ex_floating_ui` are internal, and `ex_ark` is public. Portal's CI and Docker build have never
fetched a non-public git dependency, so they need a deploy key or a GitHub App token for both repositories. This
repository's own CI fetches `ex_floating_ui` the same way and needs the same access. Making both repositories public
avoids that.

## Consumption in Portal

- `mix.exs`: the git dependency, pinned to a tag.
- `assets/js/app.js`: the hooks imported from `deps/live_date_picker`.
- `assets/css/app.css`: an `@source` line for the dependency.
- Portal deletes `lib/portal_web/components/date_picker/`, `calendarHook.js`, `dateMask.js` and their tests, keeping
  the wrapper and its page level LiveView tests.

## Migration steps

1. Portal #4764 and #4768 merge, so the move starts from reviewed code. Done.
2. `ex_floating_ui` takes Portal's `FloatingUI` (thoroai/ex_floating_ui#1), and is tagged `v0.2.0` once merged.
3. In this repository: replace `lib/` and `assets/` with the merged component, split into the modules above, add the
   Gettext backend, the styling contract and CSS, and the panels on `ex_floating_ui`. Done.
4. Port the tests and the playground into the test suite and the demo app; bring CI up to date. Done.
5. Pin `ex_floating_ui` to its tag, and tag a release.
6. In Portal: add both dependencies, swap in the wrapper, move Portal's `FloatingUI` callers onto `ex_floating_ui`,
   and delete the in-tree component and `FloatingUI`.

## Open questions

- Repository visibility: public, or internal with CI and Docker credentials in Portal and in this repository.
- `Localize` as a hard dependency, as assumed above, or optional with a fallback.
- Whether the token contract uses Portal's token names directly, as built, or library namespaced variables that
  Portal maps onto its tokens.
