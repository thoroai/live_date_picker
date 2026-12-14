defmodule DemoWeb.PlaygroundLive do
  @moduledoc """
  The Playground page: one picker driven by a pattern, a locale and a few settings, with the code it takes.
  """
  use DemoWeb, :live_view

  alias LiveDatePicker.Pattern

  @presets [
    {"US", "MM/dd/yyyy", "hh:mm:ss a", "en"},
    {"ISO", "yyyy-MM-dd", "HH:mm:ss", "en"},
    {"European", "dd.MM.y", "HH:mm", "de"},
    {"Long", "EEEE, MMMM d, y", "h:mm a", "en"},
    {"Spanish", "d 'de' MMMM 'de' y", "H:mm", "es"},
    {"Japanese", "y年M月d日", "H:mm", "ja"}
  ]

  @symbols [
    {"y, yyyy", "Year", "2026"},
    {"yy", "Two-digit year", "26"},
    {"M, MM", "Month", "8, 08"},
    {"MMM, MMMM", "Month name", "Dec, December"},
    {"d, dd", "Day of the month", "8, 08"},
    {"E, EEEE", "Weekday, shown but not typed", "Tue, Tuesday"},
    {"h, hh", "Hour on a 12-hour clock, 1 to 12", "5, 05"},
    {"H, HH", "Hour on a 24-hour clock, 0 to 23", "17"},
    {"K, k", "Hour, 0 to 11 or 1 to 24", "5, 17"},
    {"mm, ss", "Minute and second", "30"},
    {"a", "AM or PM", "PM"},
    {"zzzz", "Timezone name, shown but not typed", "Central European Standard Time"},
    {"'text'", "Literal text", "de"}
  ]

  @impl true
  def mount(_params, _session, socket) do
    {_label, date_format, time_format, locale} = hd(@presets)
    settings = %{"type" => "DateTime", "range" => "true", "date_format" => date_format, "time_format" => time_format}

    {:ok,
     socket
     |> assign(page_title: "Playground", presets: @presets, symbols: @symbols, values: %{}, error: nil)
     |> assign(locales: Enum.map(Application.get_env(:localize, :supported_locales), &to_string/1))
     |> apply_settings(Map.put(settings, "locale", locale))}
  end

  @impl true
  def handle_event("settings", %{"settings" => params}, socket) do
    {:noreply, apply_settings(socket, Map.merge(socket.assigns.settings, params))}
  end

  def handle_event("preset", %{"index" => index}, socket) do
    {_label, date_format, time_format, locale} = Enum.at(@presets, String.to_integer(index))

    settings =
      Map.merge(socket.assigns.settings, %{
        "date_format" => date_format,
        "time_format" => time_format,
        "locale" => locale
      })

    {:noreply, apply_settings(socket, settings)}
  end

  def handle_event("change", %{"pg" => params}, socket) do
    {:noreply, update(socket, :values, &cast(&1, params, [socket.assigns.picker]))}
  end

  def handle_event("change", _params, socket), do: {:noreply, socket}

  # Keeps the last picker that renders when a pattern cannot be used, and says why.
  defp apply_settings(socket, settings) do
    type = if settings["type"] == "Date", do: Date, else: DateTime
    date_format = blank_to_nil(settings["date_format"])
    time_format = if type == DateTime, do: blank_to_nil(settings["time_format"])

    case pattern_error(type, date_format, time_format) do
      nil ->
        locale = Enum.find(Application.get_env(:localize, :supported_locales), &(to_string(&1) == settings["locale"]))
        if locale, do: Localize.put_locale(locale)

        picker = %{
          id: :start,
          end: settings["range"] == "true" && :end,
          type: type,
          date_format: date_format,
          time_format: time_format,
          seconds: time_format == nil or has_seconds?(time_format)
        }

        values = if socket.assigns[:picker] && socket.assigns.picker.type == type, do: socket.assigns.values, else: %{}
        assign(socket, settings: settings, picker: picker, values: values, error: nil)

      error ->
        assign(socket, settings: settings, error: error)
    end
  end

  defp pattern_error(type, date_format, time_format) do
    example = [date_format, time_format] |> Enum.reject(&is_nil/1) |> Enum.join(" ")
    sample = if type == Date, do: Date.utc_today(), else: DateTime.utc_now()

    with false <- example == "",
         {:error, reason} <- Localize.DateTime.to_string(sample, format: example) do
      if is_exception(reason), do: Exception.message(reason), else: inspect(reason)
    else
      _formatted -> missing_fields_text(date_format, time_format)
    end
  end

  # The picker raises on a pattern missing a field it selects; this says so before it gets the pattern.
  defp missing_fields_text(date_format, time_format) do
    time_fields = if time_format && has_seconds?(time_format), do: [:hour, :minute, :second], else: [:hour, :minute]
    missing = missing_fields(date_format, [:year, :month, :day]) ++ missing_fields(time_format, time_fields)

    if missing != [] do
      "Missing #{Enum.join(missing, ", ")}. In CLDR, y is the year and Y the week year, d the day of the month and " <>
        "D the day of the year."
    end
  end

  defp missing_fields(nil, _fields), do: []

  defp missing_fields(format, fields) do
    parts = format |> Pattern.parts() |> Pattern.editable()
    Enum.reject(fields, &List.keymember?(parts, &1, 0))
  end

  defp has_seconds?(time_format), do: time_format |> Pattern.parts() |> List.keymember?(:second, 0)

  defp blank_to_nil(nil), do: nil
  defp blank_to_nil(text), do: if(String.trim(text) == "", do: nil, else: text)

  defp code(picker, locale) do
    "# Localize.put_locale(:#{locale}) in the LiveView's mount\n\n" <> snippet(picker)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current={:playground}>
      <.page_header title="Any pattern, any locale">
        Give the picker a CLDR date and time pattern and pick a locale. It shows and takes typed input in that
        pattern, with month names, AM and PM and digits from the locale. The form still receives plain
        <code>Date</code>
        values, or <code>DateTime</code>
        values in UTC.
      </.page_header>

      <div class="grid grid-cols-1 gap-6 xl:grid-cols-[22rem_1fr]">
        <div class="card h-fit border border-base-300 bg-base-200">
          <div class="card-body">
            <h2 class="card-title text-base">Settings</h2>
            <div class="flex flex-wrap gap-1">
              <button
                :for={{{label, _date, _time, _locale}, index} <- Enum.with_index(@presets)}
                type="button"
                class="btn btn-xs"
                phx-click="preset"
                phx-value-index={index}
              >
                {label}
              </button>
            </div>
            <.form
              :let={form}
              for={to_form(@settings, as: :settings)}
              id="settings-form"
              phx-change="settings"
            >
              <div class="grid grid-cols-2 gap-x-3">
                <.input type="select" field={form[:type]} label="Type" options={["DateTime", "Date"]} />
                <.input type="select" field={form[:locale]} label="Locale" options={@locales} />
              </div>
              <.input
                field={form[:date_format]}
                label="date_format"
                phx-debounce="300"
                class="input font-mono"
              />
              <.input
                :if={@settings["type"] == "DateTime"}
                field={form[:time_format]}
                label="time_format"
                phx-debounce="300"
                class="input font-mono"
              />
              <.input type="checkbox" field={form[:range]} label="Range" />
            </.form>
            <div :if={@error} role="alert" class="alert alert-error text-sm">{@error}</div>
          </div>
        </div>

        <div class="space-y-6">
          <.form :let={form} for={to_form(@values, as: :pg)} id="playground-form" phx-change="change">
            <.example
              title="Result"
              note={
                if @picker.type == DateTime,
                  do: "Seconds show when the time pattern has them.",
                  else: "A date picker ignores the time pattern."
              }
              code={code(@picker, @settings["locale"])}
            >
              <LiveDatePicker.date_picker
                id={"start-#{@settings["locale"]}-#{String.downcase(@settings["type"])}"}
                type={@picker.type}
                date_field={form[:start]}
                end_date_field={if @picker.end, do: form[:end]}
                date_format={@picker.date_format}
                time_format={@picker.time_format}
                seconds={@picker.seconds}
              />
              <:value label={if @picker.end, do: "start", else: "value"}>
                {show_value(@values["start"])}
              </:value>
              <:value :if={@picker.end} label="end">{show_value(@values["end"])}</:value>
            </.example>
          </.form>

          <div class="card border border-base-300 bg-base-200">
            <div class="card-body">
              <h2 class="card-title text-base">Pattern symbols</h2>
              <p class="text-sm text-base-content/70">
                The common CLDR symbols. Repeat a letter for a longer form: <code>M</code>, <code>MM</code>, <code>MMM</code>, <code>MMMM</code>.
              </p>
              <table class="table table-sm">
                <tbody>
                  <tr :for={{symbol, meaning, example} <- @symbols}>
                    <td class="font-mono whitespace-nowrap">{symbol}</td>
                    <td>{meaning}</td>
                    <td class="text-base-content/60">{example}</td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
