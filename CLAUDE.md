# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Library setup
mix setup              # install deps + build assets
mix setup.project      # also sets up the demo app

# Testing & quality
mix test               # run all tests
mix test test/path.exs:42  # run a single test at a line
mix check              # run all quality tools (credo, dialyxir, sobelow, audit, format check)
mix precommit          # compile --warnings-as-errors, unlock unused deps, format, test

# Asset build (rebuilds JS bundles + CSS into priv/static/)
mix assets.build

# Demo app (live Phoenix app for visual dev)
cd demo && mix phx.server
```

The `precommit` alias is the standard pre-push gate. `mix check` runs the full tool suite via `ex_check`.

## Architecture

This is a Phoenix library that ships a **date/datetime/range picker** as a `Phoenix.LiveComponent` backed by a JS hook.

### Entry point

`lib/live_date_picker.ex` — `LiveDatePicker.date_picker/1`  
A functional `Phoenix.Component` that validates attrs and delegates to `LiveDatePicker.Component`. Has a compile-time branch: if `Cldr`, `Cldr.Date`, `Cldr.DateTime` are available it enables CLDR-based format strings and auto-detection of hour format from format string; otherwise it falls back to ISO-8601 and `hour_format` atom.

### State & events

`lib/live_date_picker/component.ex` + `component.html.heex` — `LiveDatePicker.Component`  
A `Phoenix.LiveComponent` that owns all mutable state:
- Calendar navigation (current month view, week layout)
- `selected_date_range` — a `Date.range/2` covering start..end (or start..start for a single date)
- `selected_start_time` / `selected_end_time` — partial time maps `%{hour, minute, second, meridiem}`
- `selecting_end_date?` — true when awaiting the second click in a range selection

`commit_field_value/2` assembles the final hidden input value: for `Date` it's the date itself; for `DateTime` it builds the datetime in the target timezone, then shifts to UTC for the hidden input value (the display input keeps the timezone-local value).

`maybe_notify_form_change/2` fires a `"notify_changed"` push event when a field value actually changes; the JS hook catches this and dispatches a DOM `input` event so Phoenix form change tracking works.

### Styling system

`lib/live_date_picker/class_utils.ex` — `LiveDatePicker.ClassUtils`  
A compile-time `@styles` map keyed by UI element (`:container`, `:cell`, `:selected_cell`, etc.). Each entry holds `:base`, `:daisyui`, `:tailwind`, and optionally `:required` class lists. The `class/4` function resolves three overrideable layers:

| Layer | Key in override map | Meaning |
|---|---|---|
| base | `:base` | structural/layout classes (safe to override with caution) |
| default | `:default` | theme classes (daisyui or tailwind) |
| extend | `:extend` | additive classes on top |

Every UI element has a corresponding `*_class` attr on `date_picker/1` that accepts a plain string, map, or 0/1-arity function (for context-dependent classes).

### JS hook

`assets/js/live_date_picker.js` — exported as `{ Calendar: { mounted() {...} } }`  
Handles:
- Mouse hover highlight during end-date selection: walks siblings in the day grid to apply `first-date`, `last-date`, `date-in-range` CSS classes in real time (the server only knows the committed range, not the hover target).
- Time input keyboard navigation: arrow keys, Enter to advance focus, up/down to increment with Shift+arrow for ×5 jumps, clamp to `data-min`/`data-max`.
- `notify_changed` event listener: dispatches a DOM `input` event on the hidden form field so LiveView form change tracking fires.

Built into four bundles via esbuild: `esm`, `cjs`, `iife` (CDN), `iife --minify` (CDN min).

### Demo app

`demo/` is a standalone Phoenix app that depends on the library via `{:live_date_picker, path: ".."}`. Used for visual development. Has its own `mix.exs`, `mix setup`, and `mix phx.server`.

## Toolchain versions

See `.tool-versions`: Erlang 28.3, Elixir 1.19.5-otp-28, Node 24.13.0.

Dialyzer PLTs live in `priv/plts/` (gitignored). Run `mix dialyzer` to rebuild if they go stale.
