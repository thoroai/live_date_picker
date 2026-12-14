defmodule DemoWeb.DemoLive do
  @moduledoc false
  use DemoWeb, :live_view

  alias LiveDatePicker.Pattern

  @impl true
  def mount(_params, _session, socket) do
    today = Date.utc_today()
    now = DateTime.truncate(DateTime.utc_now(), :second)

    sections = [
      %{
        title: "Dates",
        intro: "A single date or a range. Type it in the shown format, or pick it from the calendar.",
        cases: [
          %{title: "Date", note: "A single date.", type: Date, start: "date_single"},
          %{
            title: "Date range",
            note: "Start and end dates. Either end can be left open.",
            type: Date,
            start: "date_range_start",
            end: "date_range_end"
          },
          %{
            title: "Limits",
            note: "Only the 10 days either side of today can be picked.",
            type: Date,
            start: "date_limits_start",
            end: "date_limits_end",
            min: Date.add(today, -10),
            max: Date.add(today, 10)
          }
        ]
      },
      %{
        title: "Datetimes",
        intro: "Times are picked in a timezone and handed to the form in UTC.",
        cases: [
          %{title: "Datetime", note: "A single datetime.", type: DateTime, start: "dt_single"},
          %{
            title: "Prefilled range",
            note: "The last 7 days, set by the page on load.",
            type: DateTime,
            start: "dt_prefilled_start",
            end: "dt_prefilled_end"
          },
          %{
            title: "Open start",
            note: "Only an end is set: everything up to now.",
            type: DateTime,
            start: "dt_open_start",
            end: "dt_open_end"
          },
          %{
            title: "Without seconds",
            note: "No seconds input. An end still runs to :59, so its last minute is included.",
            type: DateTime,
            start: "dt_no_seconds_start",
            end: "dt_no_seconds_end",
            seconds: false
          },
          %{
            title: "Limits",
            note: "From 14 days ago at 08:00 UTC up to now. Times past a limit snap to it.",
            type: DateTime,
            start: "dt_limits_start",
            end: "dt_limits_end",
            min: DateTime.new!(Date.add(today, -14), ~T[08:00:00]),
            max: now
          }
        ]
      },
      %{
        title: "Timezones",
        intro: "A timezone can be fixed, or a field of the form that the user changes with the globe button.",
        cases: [
          %{
            title: "Timezone picker",
            note: "Changing the timezone keeps the wall clock and shifts the UTC value.",
            type: DateTime,
            start: "dt_tz_start",
            end: "dt_tz_end",
            tz: "dt_tz"
          },
          %{
            title: "Fixed timezone",
            note: "Always New York, with no picker.",
            type: DateTime,
            start: "dt_static_start",
            end: "dt_static_end",
            static_tz: "America/New_York"
          },
          %{
            title: "Timezone in the format",
            note: "The zone is shown but not typed.",
            type: DateTime,
            start: "dt_zone_start",
            end: "dt_zone_end",
            tz: "dt_zone_tz",
            date_format: "MMM d, y",
            time_format: "h:mm aa zzzz",
            seconds: false
          }
        ]
      },
      %{
        title: "Typing",
        intro: "Any CLDR pattern can be typed. The mask fills in separators and names as you go.",
        cases: [
          %{
            title: "Month and weekday names",
            note: ~s(Try typing "dec 8 2026 5 30 p".),
            type: DateTime,
            start: "dt_names_start",
            end: "dt_names_end",
            date_format: "EEEE, MMMM d, y",
            time_format: "h:mm aa",
            seconds: false
          },
          %{
            title: "Digits, day first",
            note: ~s(Try typing "08122026 1730".),
            type: DateTime,
            start: "dt_digits_start",
            end: "dt_digits_end",
            date_format: "dd.MM.y",
            time_format: "HH:mm",
            seconds: false
          }
        ]
      }
    ]

    values = %{
      "dt_tz" => "Etc/UTC",
      "dt_zone_tz" => "America/New_York",
      "dt_zone_start" => DateTime.shift(now, day: -1),
      "dt_zone_end" => now,
      "dt_prefilled_start" => DateTime.shift(now, week: -1),
      "dt_prefilled_end" => now,
      "dt_open_end" => now
    }

    {:ok,
     assign(socket,
       page_title: "LiveDatePicker",
       sections: sections,
       cases: Enum.flat_map(sections, & &1.cases),
       values: values,
       submitted: %{"sub_start" => nil, "sub_end" => nil},
       custom: %{
         "date_format" => "EEEE, d MMM y",
         "time_format" => "h:mm a",
         "locale" => to_string(Localize.get_locale().cldr_locale_id),
         "seconds" => false,
         "custom_start" => nil,
         "custom_end" => nil
       },
       custom_formats: %{date: "EEEE, d MMM y", time: "h:mm a", seconds: false},
       custom_error: nil
     )}
  end

  @impl true
  def handle_event("custom", %{"custom" => params}, socket) do
    custom =
      socket.assigns.custom
      |> Map.merge(Map.take(params, ["date_format", "time_format", "locale", "seconds"]))
      |> put_param(params, "custom_start", DateTime)
      |> put_param(params, "custom_end", DateTime)

    locale = Enum.find(Application.get_env(:localize, :supported_locales), &(to_string(&1) == custom["locale"]))
    if locale, do: Localize.put_locale(locale)

    formats = %{
      date: blank_to_nil(custom["date_format"]),
      time: blank_to_nil(custom["time_format"]),
      seconds: custom["seconds"] in [true, "true"]
    }

    example = [formats.date, formats.time] |> Enum.reject(&is_nil/1) |> Enum.join(" ")

    socket =
      case example == "" || Localize.DateTime.to_string(DateTime.utc_now(), format: example) do
        {:error, reason} ->
          assign(socket, :custom_error, error_text(reason))

        _valid ->
          case missing_fields_text(formats) do
            nil -> assign(socket, custom_formats: formats, custom_error: nil)
            text -> assign(socket, :custom_error, text)
          end
      end

    {:noreply, assign(socket, :custom, custom)}
  end

  def handle_event("submit", %{"sub" => params}, socket) do
    submitted =
      socket.assigns.submitted
      |> put_param(params, "sub_start", DateTime)
      |> put_param(params, "sub_end", DateTime)

    {:noreply, assign(socket, :submitted, submitted)}
  end

  def handle_event("change", %{"pg" => params}, socket) do
    values =
      Enum.reduce(socket.assigns.cases, socket.assigns.values, fn picker_case, values ->
        values
        |> put_param(params, picker_case[:start], picker_case.type)
        |> put_param(params, picker_case[:end], picker_case.type)
        |> put_param(params, picker_case[:tz], :timezone)
      end)

    {:noreply, assign(socket, :values, values)}
  end

  def handle_event("change", _params, socket), do: {:noreply, socket}

  defp blank_to_nil(text), do: if(String.trim(text) == "", do: nil, else: text)

  defp error_text(%{__exception__: true} = exception), do: Exception.message(exception)
  defp error_text(reason), do: inspect(reason)

  # The picker raises on a format missing a field it selects; this says so before it gets the format.
  defp missing_fields_text(formats) do
    time_fields = if formats.seconds, do: [:hour, :minute, :second], else: [:hour, :minute]
    missing = missing_fields(formats.date, [:year, :month, :day]) ++ missing_fields(formats.time, time_fields)

    if missing != [] do
      "Missing #{Enum.join(missing, ", ")}. " <>
        "In CLDR, y is the year and Y the week year, d the day of the month and D the day of the year."
    end
  end

  defp missing_fields(nil, _fields), do: []

  defp missing_fields(format, fields) do
    parts = format |> Pattern.parts() |> Pattern.editable()
    Enum.reject(fields, &List.keymember?(parts, &1, 0))
  end

  defp put_param(values, _params, nil, _type), do: values

  defp put_param(values, params, name, type) do
    case Map.fetch(params, name) do
      {:ok, raw} -> Map.put(values, name, parse(raw, type))
      :error -> values
    end
  end

  # Like a changeset cast: text that is not a date stays as the raw value, which the readout shows as invalid.
  defp parse("", _type), do: nil
  defp parse(raw, :timezone), do: raw

  defp parse(raw, Date) do
    case Date.from_iso8601(raw) do
      {:ok, date} -> date
      {:error, _reason} -> raw
    end
  end

  defp parse(raw, DateTime) do
    case DateTime.from_iso8601(raw) do
      {:ok, datetime, _offset} -> datetime
      {:error, _reason} -> raw
    end
  end

  defp show_value(nil), do: "open"
  defp show_value(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)
  defp show_value(%Date{} = date), do: Date.to_iso8601(date)
  defp show_value(raw) when is_binary(raw), do: "invalid: #{inspect(raw)}"

  attr :title, :string, required: true
  attr :note, :string, required: true
  attr :code, :string, default: nil
  slot :inner_block, required: true

  slot :value do
    attr :label, :string, required: true
  end

  defp example(assigns) do
    ~H"""
    <div class="rounded-box border border-base-300 bg-base-100 p-5">
      <h3 class="font-semibold">{@title}</h3>
      <p class="mt-1 mb-4 text-sm text-base-content/60">{@note}</p>
      {render_slot(@inner_block)}
      <dl class="mt-3 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-1 text-xs">
        <%= for value <- @value do %>
          <dt class="text-base-content/50">{value.label}</dt>
          <dd class="font-mono break-all">{render_slot(value)}</dd>
        <% end %>
      </dl>
      <details :if={@code} class="mt-3 text-xs">
        <summary class="cursor-pointer text-base-content/50 select-none">Code</summary>
        <pre class="mt-2 overflow-x-auto rounded-field bg-base-200 p-3"><code>{@code}</code></pre>
      </details>
    </div>
    """
  end

  # The HEEx call that renders a case's picker.
  defp snippet(picker_case) do
    attrs =
      [
        ~s(id="#{picker_case.start}"),
        "type={#{inspect(picker_case.type)}}",
        "date_field={@form[:#{picker_case.start}]}",
        picker_case[:end] && "end_date_field={@form[:#{picker_case[:end]}]}",
        picker_case[:tz] && "timezone={@form[:#{picker_case[:tz]}]}",
        picker_case[:static_tz] && ~s(timezone="#{picker_case[:static_tz]}"),
        picker_case[:min] && "min={#{inspect(picker_case[:min])}}",
        picker_case[:max] && "max={#{inspect(picker_case[:max])}}",
        picker_case[:date_format] && ~s(date_format="#{picker_case[:date_format]}"),
        picker_case[:time_format] && ~s(time_format="#{picker_case[:time_format]}"),
        Map.get(picker_case, :seconds, true) || "seconds={false}"
      ]
      |> Enum.filter(&is_binary/1)
      |> Enum.map_join("\n", &("  " <> &1))

    "<LiveDatePicker.date_picker\n#{attrs}\n/>"
  end
end
