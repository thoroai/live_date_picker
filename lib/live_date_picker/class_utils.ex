defmodule LiveDatePicker.ClassUtils do
  @moduledoc """
  Class resolution utilities for the `LiveDatePicker` styling system.

  Every visible element in the date picker is independently styleable. Each element has a
  corresponding `*_class` attr on `LiveDatePicker.date_picker/1` (see `class_attrs/0` for the
  full list). Callers pass a value for any of these attrs to customize that element's classes.

  ## How classes are resolved

  Classes are assembled from three ordered layers:

  | Layer | Role |
  |---|---|
  | **base** | Structural / layout classes. Always present. Changing these may break the layout. |
  | **default** | Theme classes — the opinionated look for the active `:style` (`:tailwind` or `:daisyui`). |
  | **extend** | Additive classes appended after the default. Intended for tweaks that don't replace the theme. |

  The `c/2`–`c/5` functions implement this resolution. The `override` argument (the caller-supplied
  `*_class` value) controls which layers are replaced or supplemented:

  - **`nil`** — use base + default as-is (no override).
  - **Binary string** — treated as `:extend`; appended after the default.
  - **`%{base: …}`** — replace the base layer. `:default` and `:extend` keys are optional and
    independently override their respective layers.
  - **`%{default: …}`** — replace the default layer only; base is preserved.
  - **`%{extend: …}`** — append to the default; base and default are preserved.
  - **0-arity function** — called at render time; the return value is used as the override.
  - **1-arity function** — called with a context map; useful for per-cell or per-day conditional
    classes (e.g. highlighting selected cells differently). Pass the context as the 5th argument
    to `c/5`.

  ## Typical usage in templates

  The component resolves each element's classes at render time by calling `c/4` or `c/5` with:
  - the hardcoded base string for that element,
  - a `@styles` keyword list containing `:daisyui` and `:tailwind` defaults,
  - the active `:style` atom, and
  - the caller's `*_class` override (or `nil`).

  The result is a list of strings/nils that Phoenix renders into the `class` attribute, with `nil`
  entries automatically omitted.
  """

  @class_attrs [
    container_class: "The outermost container wrapping the entire component.",
    inputs_container_class: "Container wrapping the text inputs for date selection.",
    date_input_class: "The text input for the date or start date.",
    date_to_class: "The separator element displayed between the start and end date inputs.",
    end_date_input_class: "The text input for the end date in a range selection.",
    calendar_button_container_class: "Container wrapping the calendar toggle button.",
    calendar_button_class: "The button that opens and closes the calendar dropdown.",
    outer_picker_container_class: "The outer container of the calendar dropdown panel.",
    inner_picker_container_class: "The inner container of the calendar dropdown panel.",
    calendar_container_class: "Container for the calendar grid and navigation header.",
    calendar_class: "The calendar grid element.",
    month_year_class: "The month and year header displayed above the calendar grid.",
    week_day_class: "Individual day-of-week header cells (e.g. Mon, Tue, ...).",
    cells_container_class: "Container wrapping the grid of day cells.",
    cell_grid_class: "The grid element containing individual day cells.",
    cell_class: "Individual day cells in the calendar grid.",
    selected_cell_class: "Day cells that are selected or within the selected range.",
    cell_number_pos_class: "Positioning wrapper for the day number within a cell.",
    actions_container_class: "Container for the action buttons at the bottom of the calendar.",
    action_today_class: "The 'Today' button that navigates to the current date.",
    action_clear_class: "The 'Clear' button that clears the selected date.",
    action_hide_time_class: "The button that hides the time picker.",
    time_picker_container_class: "Container for the time picker section.",
    time_to_class: "The separator element between the start and end time inputs.",
    time_class: "Time input elements."
  ]

  def class_attrs, do: @class_attrs

  @typedoc """
  A map that selectively overrides one or more class layers for a UI element.

  All keys are optional. Omitted keys fall through to the built-in value for that layer.

  - `:base` — replaces the structural/layout classes. Use with care; these classes affect
    positioning and visibility, not just appearance.
  - `:default` — replaces the theme classes (the daisyui or tailwind defaults) without
    touching the base or the extend layer.
  - `:extend` — appended after the default; useful for one-off tweaks that should stack on
    top of the active theme rather than replace it.

  When `:base` is present, `:default` and `:extend` may also be supplied in the same map to
  override all three layers at once.
  """
  @type class_map :: %{optional(:base) => any(), optional(:default) => any(), optional(:extend) => any()}

  @doc """
  Resolves Tailwind class strings for a UI element from three overrideable layers.

  `base` is always applied; `theme` is a keyword list of style-specific defaults keyed by
  style atom (e.g. `[daisyui: "...", tailwind: "..."]`); `override` is the caller-supplied
  value for a `*_class` attr.

  ## The `override` parameter

  Controls which layers are replaced. Each layer is output in order: base → default → extend.

  **`nil`** — no change; output is `[base, theme[style]]`:

      iex> LiveDatePicker.ClassUtils.c("rounded", [daisyui: "input"], :daisyui, nil)
      ["rounded", "input"]

  **Binary string** — treated as `:extend`; appended after the theme default:

      iex> LiveDatePicker.ClassUtils.c("rounded", [daisyui: "input"], :daisyui, "mt-2")
      ["rounded", "input", "mt-2"]

  **Map with `:base`** — replaces the base layer. `:default` and `:extend` keys are optional
  and independently override their respective layers:

      iex> LiveDatePicker.ClassUtils.c("rounded", [daisyui: "input"], :daisyui, %{base: "rounded-lg"})
      ["rounded-lg", "input", nil]
      iex> LiveDatePicker.ClassUtils.c(
      ...>   "rounded",
      ...>   [daisyui: "input"],
      ...>   :daisyui,
      ...>   %{base: "rounded-lg", default: "border", extend: "mt-2"}
      ...> )
      ["rounded-lg", "border", "mt-2"]

  **Map with `:default`** (no `:base`) — replaces the theme default; base is preserved:

      iex> LiveDatePicker.ClassUtils.c("rounded", [daisyui: "input"], :daisyui, %{default: "border"})
      ["rounded", "border", nil]

  **Map with `:extend`** only — appended after the theme default; base and default preserved:

      iex> LiveDatePicker.ClassUtils.c("rounded", [daisyui: "input"], :daisyui, %{extend: "mt-2"})
      ["rounded", "input", "mt-2"]

  **0-arity function** — called at render time; return value is used as the override:

      iex> LiveDatePicker.ClassUtils.c("rounded", [], nil, fn -> "mt-2" end)
      ["rounded", nil, "mt-2"]

  **1-arity function** — called with `context`; return value is used as the override. Pass
  `context` as the 5th arg when the override may be a 1-arity function:

      iex> LiveDatePicker.ClassUtils.c(
      ...>   "rounded",
      ...>   [],
      ...>   nil,
      ...>   fn ctx -> ctx[:active] && "font-bold" end,
      ...>   %{active: true}
      ...> )
      ["rounded", nil, "font-bold"]
  """
  @spec c(any(), any()) :: list()
  def c(base, override), do: c(base, [], nil, override, nil)

  @spec c(any(), keyword(), atom() | nil, any()) :: list()
  def c(base, theme, style, override), do: c(base, theme, style, override, nil)

  @spec c(any(), keyword(), atom() | nil, any(), any()) :: list()
  def c(base, theme, style, fun, ctx) when is_function(fun, 0), do: c(base, theme, style, fun.(), ctx)
  def c(base, theme, style, fun, ctx) when is_function(fun, 1), do: c(base, theme, style, fun.(ctx), ctx)
  def c(base, theme, style, nil, _), do: [base, theme_class(theme, style)]
  def c(base, theme, style, s, _) when is_binary(s), do: [base, theme_class(theme, style), s]
  def c(_, theme, style, %{base: b} = ov, _), do: [b, ov[:default] || theme_class(theme, style), ov[:extend]]
  def c(base, _, _, %{default: d} = ov, _), do: [base, d, ov[:extend]]
  def c(base, theme, style, %{extend: e}, _), do: [base, theme_class(theme, style), e]

  defp theme_class([], _), do: nil
  defp theme_class(nil, _), do: nil
  defp theme_class(theme, style), do: Keyword.get(theme, style)
end
