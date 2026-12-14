defmodule LiveDatePicker do
  @moduledoc """
  A date, datetime or range picker for Phoenix forms, typed in any CLDR pattern or picked from a calendar.

  See the README for setup: the `Calendar` hook, the Tailwind `@source` line and the theme tokens.
  """

  use Phoenix.Component

  alias Phoenix.HTML.FormField

  @default_date_format "MM/dd/yyyy"
  @default_time_format "hh:mm:ss aa"

  # Functional
  attr(:id, :string, required: true)
  attr(:type, :any, default: DateTime, values: ["date", "datetime", Date, DateTime])

  attr(:current_date, Date,
    doc: "Sets the date the calendar is viewing. The 'Today' button will jump back to this date as well."
  )

  attr(:date_field, FormField,
    required: true,
    doc: "The form field for a date/datetime or the start of a date/datetime range."
  )

  attr(:end_date_field, FormField, default: nil, doc: "The form field for the end of a date/datetime range.")

  attr(:required, :boolean,
    default: false,
    doc: "Marks both fields as required, so the browser asks for them before the form submits. A pattern that cannot be
       typed makes the visible inputs readonly, which constraint validation skips: the form then has to check for itself."
  )

  attr(:min, :any,
    default: nil,
    doc: "The earliest selectable value, of the picker's `type`. Earlier days are disabled and earlier times snap to it."
  )

  attr(:max, :any,
    default: nil,
    doc: "The latest selectable value, of the picker's `type`. Later days are disabled and later times snap to it."
  )

  attr(:seconds, :boolean,
    default: true,
    doc: "Shows and selects seconds in a datetime picker. Without them the seconds are hidden: \"Now\" commits the
      whole minute, and \"End of day\" and the default end time still end at :59 so the last minute is included."
  )

  # Formatting
  attr(:date_placeholder, :string, default: nil, doc: "A placeholder string for the date input.")

  attr(:end_date_placeholder, :string,
    default: nil,
    doc: "A placeholder string for the end date input. Only applicable if an end date field has been supplied."
  )

  attr(:format_month_year, {:fun, 1}, doc: "A 1-arity function which takes the current date as a Date and formats it to a
       string representing the month and year displayed by the picker.")

  attr(:format_week_day, {:fun, 1}, doc: "A 1-arity function which takes the current date as a Date and formats it to a
       string representing the day of week (e.g. sun, mon, ...) displayed by the picker.")

  attr(:format_day, {:fun, 1}, doc: "A 1-arity function which takes a calendar cell day as a Date and formats it
       to a string representing the day of the cell displayed by the picker.")

  attr(:date_format, :string,
    default: nil,
    doc: ~s(A CLDR pattern, like `"MMM d, y"`, for showing and typing the date. Defaults to `"MM/dd/yyyy"`. Weekdays
      and eras are shown but left out while typing. Raises without a year, month and day.)
  )

  attr(:time_format, :string,
    default: nil,
    doc: "A CLDR pattern, like `\"h:mm:ss aa\"`, for showing and typing the time of a datetime picker. Defaults to
      `\"hh:mm:ss aa\"`. Raises without an hour, minute and second, or without an hour and minute when `seconds` is
      false."
  )

  attr(:timezone, :any,
    default: nil,
    doc: "The timezone that the input is selecting in. This only affects datetime representation. Form values are always
      submitted in UTC as an ISO8601 string.

      Accepts one of three shapes:

        * `nil` — `\"Etc/UTC\"`.
        * a timezone string — a static timezone the user cannot change.
        * a `Phoenix.HTML.FormField` — the field is the source of truth for the timezone and the timezone picker is
          rendered. The picker's select is an ordinary input of the enclosing form, so the caller handles the change
          like any other form input and is free to source the timezone from anywhere (url params, a changeset, ...).
          Changing the timezone keeps the same displayed time, but shifts the submitted form results to the appropriate
          UTC time. A value that is not a timezone reads as `\"Etc/UTC\"`."
  )

  slot(:timezone_select,
    doc: "Replaces the timezone picker's native select, such as with a searchable one. It must be an input named after
      the `timezone` field."
  )

  def date_picker(%{date_field: %FormField{}, end_date_field: end_date_field} = assigns)
      when is_nil(end_date_field) or is_struct(end_date_field, FormField) do
    input_format =
      drop_seconds(
        %{
          date_format: assigns.date_format || @default_date_format,
          time_format: assigns.time_format || @default_time_format
        },
        assigns.seconds
      )

    assigns =
      assigns
      |> update(:type, fn
        "date" -> Date
        "datetime" -> DateTime
        type when is_atom(type) -> type
      end)
      |> assert_field_type()
      |> assert_limit_types()
      |> assert_complete_formats(input_format)
      |> update(:timezone, &normalize_timezone/2)
      |> then(fn %{timezone: timezone} = assigns ->
        assign(assigns, :current_date, calendar_date(assigns[:current_date], timezone))
      end)
      |> assign(:hour_format, hour_format(input_format.time_format))
      |> then(fn assigns ->
        display_pattern =
          if assigns.type == DateTime,
            do: "#{input_format.date_format} #{input_format.time_format}",
            else: input_format.date_format

        assign(assigns, :display_pattern, display_pattern)
      end)
      |> assign_new(:format_month_year, fn -> &format_month_year/1 end)
      |> assign_new(:format_week_day, fn -> &format_week_day/1 end)
      |> assign_new(:format_day, fn -> &format_day/1 end)
      |> assign_new(:timezone_select, fn -> [] end)

    ~H"""
    <.live_component
      id={@id}
      module={LiveDatePicker.Component}
      type={@type}
      current_date={@current_date}
      date_field={@date_field}
      end_date_field={@end_date_field}
      hour_format={@hour_format}
      seconds?={@seconds}
      min={@min}
      max={@max}
      timezone={@timezone}
      required={@required}
      date_placeholder={@date_placeholder}
      end_date_placeholder={@end_date_placeholder}
      format_month_year={@format_month_year}
      format_week_day={@format_week_day}
      format_day={@format_day}
      display_pattern={@display_pattern}
      timezone_select={@timezone_select}
    />
    """
  end

  defp assert_field_type(
         %{
           type: type,
           date_field: %FormField{value: %date_field_struct{}},
           end_date_field: %FormField{value: end_date_field}
         } = assigns
       ) do
    if date_field_struct != type,
      do: raise(ArgumentError, message: "Datepicker date_field value is not a #{inspect(type)}.")

    case end_date_field do
      %end_date_field_struct{} when end_date_field_struct != date_field_struct ->
        raise ArgumentError,
          message:
            "Datepicker expected both date_field and end_date_field values to be a #{inspect(type)}. [date_field=#{inspect(date_field_struct)}, end_date_field=#{inspect(end_date_field_struct)}]"

      _ ->
        assigns
    end
  end

  defp assert_field_type(assigns), do: assigns

  @date_fields [year: "y", month: "M", day: "d"]
  @time_fields [hour: "h, H, K or k", minute: "m", second: "s"]

  # A caller's formats must hold every field the picker selects: a year, month and day, and for a datetime an hour,
  # minute and second, the second only while `seconds` is on. The default formats always do.
  defp assert_complete_formats(assigns, input_format) do
    if assigns.date_format, do: assert_fields!(:date_format, assigns.date_format, @date_fields)

    if assigns.type == DateTime and assigns.time_format do
      required = if assigns.seconds, do: @time_fields, else: Keyword.delete(@time_fields, :second)
      assert_fields!(:time_format, input_format.time_format, required)
    end

    assigns
  end

  defp assert_fields!(attr, format, required) do
    parts = format |> LiveDatePicker.Pattern.parts() |> LiveDatePicker.Pattern.editable()
    missing = for {field, letters} <- required, not List.keymember?(parts, field, 0), do: {field, letters}

    if missing != [] do
      raise ArgumentError,
        message:
          "Datepicker #{attr} #{inspect(format)} has no " <>
            Enum.map_join(missing, ", ", fn {field, letters} -> "#{field} (#{letters})" end) <>
            "." <> missing_fields_hint(format, missing)
    end
  end

  # The usual slips: a moment.js style pattern, where CLDR reads `YYYY` as the week year and `DD` as the day of the
  # year, and a time without seconds while the picker selects them.
  defp missing_fields_hint(format, missing) do
    moment_hint =
      if format =~ ~r/[YD]/,
        do:
          " In CLDR, Y is the week year and D the day of the year. " <>
            "Did you mean #{format |> String.replace("Y", "y") |> String.replace("D", "d") |> inspect()}?",
        else: ""

    seconds_hint = if Keyword.has_key?(missing, :second), do: " Add ss, or pass seconds={false}.", else: ""
    moment_hint <> seconds_hint
  end

  defp assert_limit_types(%{type: type} = assigns) do
    for key <- [:min, :max], limit = assigns[key], not is_nil(limit), not is_struct(limit, type) do
      raise ArgumentError, message: "Datepicker #{key} is not a #{inspect(type)}. [#{key}=#{inspect(limit)}]"
    end

    assigns
  end

  @etc_utc "Etc/UTC"

  @spec normalize_timezone(FormField.t() | String.t() | nil, map()) :: FormField.t() | String.t()
  defp normalize_timezone(%FormField{value: value} = field, assigns) do
    timezone = if TzExtra.time_zone_id_exists?(value), do: value, else: normalize_timezone(nil, assigns)

    if assigns.type == DateTime, do: %{field | value: timezone}, else: timezone
  end

  defp normalize_timezone(timezone, _assigns) when is_binary(timezone), do: timezone
  defp normalize_timezone(nil, _assigns), do: @etc_utc

  # The month the calendar opens on: the caller's date, or today in the picker's timezone when it gives none or nil.
  defp calendar_date(nil, timezone), do: local_today(timezone)
  defp calendar_date(%DateTime{} = current_date, _timezone), do: DateTime.to_date(current_date)
  defp calendar_date(%Date{} = current_date, _timezone), do: current_date

  defp local_today(%FormField{value: timezone}), do: local_today(timezone)
  defp local_today(timezone), do: timezone |> DateTime.now!() |> DateTime.to_date()

  defp format_month_year(%Date{} = date), do: Localize.Date.to_string!(date, format: "MMMM YYYY")
  defp format_week_day(%Date{} = date), do: Localize.Date.to_string!(date, format: "E")
  defp format_day(%Date{} = date), do: Localize.Date.to_string!(date, format: "dd")

  defp drop_seconds(input_format, true = _seconds), do: input_format

  defp drop_seconds(input_format, false = _seconds),
    do: Map.update!(input_format, :time_format, &String.replace(&1, ~r/[:.]s+/, ""))

  # The hour numbering of a time pattern's hour field: K (0-11), h (1-12), H (0-23) or k (1-24).
  defp hour_format(time_format) do
    Enum.find_value(LiveDatePicker.Pattern.parts(time_format), :h23, fn
      {:hour, "K" <> _} -> :h11
      {:hour, "h" <> _} -> :h12
      {:hour, "H" <> _} -> :h23
      {:hour, "k" <> _} -> :h24
      _part -> nil
    end)
  end
end
