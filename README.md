# LiveDatePicker

## Features

## Installation

Add `live_date_picker` and all of its dependencies to to your `mix.exs`.

```elixir
def deps do
  [
    {:live_date_picker, git: "git@github.com/thoroai/live_date_picker.git"},
    {:ex_floating_ui, git: "git@github.com/thoroai/ex_floating_ui.git"},

    # Optional but recommended
    {:ex_cldr, "~> 2.37"},
    {:ex_cldr_dates_times, "~> 2.0"}, # required if you include :ex_cldr
    {:tz, "~> 0.28"}
  ]
end
```

Next, setup the `live_date_picker` and `ex_floating_ui` hooks and css in your `app.js` and `app.css`.

```javascript
// assets/js/app.js
import { Socket } from "phoenix";
import { LiveSocket } from "phoenix_live_view";
import live_date_picker from "live_date_picker";
import ex_floating_ui from "ex_floating_ui";

let liveSocket = new LiveSocket("/live", Socket, {
  hooks: { ...live_date_picker, ...ex_floating_ui },
});
```

```css
/* assets/css/app.css */
@import "tailwindcss";
@source "../deps/live_date_picker/lib/**/*.*ex";
@source "../deps/ex_floating_ui/lib/ex_floating_ui.ex";
```

### Hour Inputs & Formatting

It is recommended to include [:ex_cldr]() as a dependency for a richer and fuller out of the box experience.

> [!NOTE]
> [:ex_cldr_dates_times]() must be included when using `:ex_cldr`.

It is possible to get desired formatting and user time inputs without the use of `:ex_cldr`, but the inclusion
of `:ex_cldr` enables date and datetime formatting through the use of simple CLDR format strings. The date picker
will also automatically adjust its hour input to 11, 12, 23, or 24 formats from the format string.

A minimal configuration of CLDR for the date picker is required.

```elixir
defmodule MyApp.Cldr do
  use Cldr, otp_app: :my_app, providers: [Cldr.Number, Cldr.Calendar, Cldr.DateTime]
end
```

The CLDR backend can then be configured in `config/config.exs`

```elixir
config :ex_cldr, default_backend: MyApp.Cldr
```

### Selecting DateTimes relative to Time Zones

To have datetimes display and be selected as a certain timezone, a timezone database needs to be installed.
Any timezone database will do, but it is recommended to use [:tz](https://hexdocs.pm/tz/readme.html).
A timezone can then be supplied to the date picker. Datetimes will be selected in that timezone. The time
zone aware datetime will then be submitted to the form shifted to UTC. Without installing and setting up any
timezone database, Elixir's builtin `Calendar.UTCOnlyTimeZoneDatabase` is used.

## Styling

The date picker tries not to assume a project's look and feel. As a best effort, the date picker will use DaisyUI
classes by default to style based on page theme. Otherwise, it is recommended to override the DaisyUI classes by
wrapping the date picker in your own component.

All styled portions of the date picker will consist of `:base`, `:default`, and `:extend` classes. These provide
entry points for styling and customization.

- `:base` classes are reserved for classes deemed to be necessary, or are discouraged to be overridden as they contribute
  to the overall, look, feel, and function of the date picker. Override these at your own discretion,
- `:default` classes are set aside for styling based on theme. Default classes will primarily consist of DaisyUI theming,
  and can otherwise be overridden.
- `:extend` classes are any additional classes to be add on top of the base and default classes.

There are also `:required` classes. These are classes you cannot override since they are deemed to be absolutely necessary
for the layout and functionality of the date picker.
