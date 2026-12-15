# LiveDatePicker

A date, datetime or range picker for Phoenix LiveView forms. Values can be typed in any CLDR pattern or picked from a
calendar, in a static or user-selected timezone. Form values are submitted in UTC as ISO 8601 strings.

Run the demo from the repository root with `mix demo`.

## Installation

Add `live_date_picker` and `ex_floating_ui`, which positions its panels, to your `mix.exs`. The icons come from
Heroicons, as in a new Phoenix app.

```elixir
def deps do
  [
    {:live_date_picker, github: "thoroai/live_date_picker"},
    {:ex_floating_ui, github: "thoroai/ex_floating_ui"},
    {:heroicons,
     github: "tailwindlabs/heroicons", tag: "v2.2.0", sparse: "optimized", app: false, compile: false, depth: 1}
  ]
end
```

`ex_floating_ui` encodes its configuration with Elixir's built-in `JSON`, and the picker reads timezones from `Tz`:

```elixir
# config/config.exs
config :phoenix, :json_library, JSON
config :elixir, :time_zone_database, Tz.TimeZoneDatabase
```

Register both hooks:

```javascript
// assets/js/app.js
import live_date_picker from "live_date_picker";
import ex_floating_ui from "ex_floating_ui";

let liveSocket = new LiveSocket("/live", Socket, {
  hooks: { ...live_date_picker, ...ex_floating_ui },
});
```

Let Tailwind see the picker's classes, and import its default colors after Tailwind:

```css
/* assets/css/app.css */
@import "tailwindcss";
@import "../../deps/live_date_picker/assets/css/live_date_picker.css";
@source "../../deps/live_date_picker/lib";
@source "../../deps/ex_floating_ui/lib";
@plugin "../vendor/heroicons";
```

## Usage

```heex
<.form for={@form} phx-change="validate">
  <LiveDatePicker.date_picker
    id="period"
    type={DateTime}
    date_field={@form[:start]}
    end_date_field={@form[:end]}
    timezone={@form[:timezone]}
  />
</.form>
```

Leave out `end_date_field` for a single value, and use `type={Date}` for dates without a time. `timezone` takes `nil`
(UTC), a fixed timezone name, or a form field, which also renders a timezone select. See `LiveDatePicker.date_picker/1`
for the other attributes: `min`, `max`, `seconds`, `required`, the date and time patterns, and the calendar labels.

## Styling

The picker is styled with Tailwind classes that read theme tokens: `base-*`, `base-content`, `undertone-*`,
`overtone`, `primary-*`, `link`, `danger` and `error-500`. `live_date_picker.css` gives each a light and dark default.
An app that defines the same tokens, as a daisyUI theme does `--color-base-*`, overrides them.

## Translations

The picker's labels and messages go through its own Gettext backend, `LiveDatePicker.Gettext`, which ships English
only. Two steps translate them:

1. **Set its locale.** Gettext keeps a locale per backend, so set the picker's alongside your app's, for example in
   the `on_mount` that sets your locale: `Gettext.put_locale(LiveDatePicker.Gettext, locale)`. With `Localize.Plug`,
   pass both backends: `gettext: [MyApp.Gettext, LiveDatePicker.Gettext]`.
2. **Supply the translations** from your app by pointing the backend at a folder of `.po` files:

   ```elixir
   # config/config.exs
   config :live_date_picker, LiveDatePicker.Gettext, priv: Path.expand("../priv/gettext/live_date_picker", __DIR__)
   ```

   Start each locale from the library's `priv/gettext/default.pot`, for example by copying it into that folder and
   running `mix gettext.merge priv/gettext/live_date_picker --locale es`. The path must be absolute, because the
   dependency compiles from its own directory. The folder replaces the library's own translations, and changing the
   setting takes `mix deps.compile live_date_picker --force`.
