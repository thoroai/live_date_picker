defmodule LiveDatePicker.DatePickerTestLive do
  @moduledoc false
  use Phoenix.LiveView

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:type, Date)
     |> assign(:date_field, form_field(:start_date, nil))
     |> assign(:end_date_field, nil)
     |> assign(:preferences, %{})
     |> assign(:timezone, nil)
     |> assign(:seconds, true)
     |> assign(min: nil, max: nil)
     |> assign(:current_date, ~D[2024-01-01])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    type = parse_type(params)
    preferences = parse_preferences(params)

    {:noreply,
     socket
     |> assign(:type, type)
     |> assign(:date_field, parse_date_field(params, type))
     |> assign(:end_date_field, parse_end_date_field(params, type))
     |> assign(:preferences, preferences)
     |> assign(:timezone, params |> parse_timezone() |> preferred_timezone(preferences))
     |> assign(:seconds, not Map.has_key?(params, "no_seconds"))
     |> assign(min: parse_limit(params["min"], type), max: parse_limit(params["max"], type))}
  end

  defp parse_limit(nil, _type), do: nil
  defp parse_limit(iso, Date), do: Date.from_iso8601!(iso)
  defp parse_limit(iso, _type), do: parse_datetime!(iso)

  # `?tz_field=<zone>` hands the picker a form field to own the timezone, `?tz_static=<zone>` a plain string, and
  # neither leaves it nil.
  defp parse_timezone(%{"tz_field" => timezone}), do: form_field(:timezone, timezone)
  defp parse_timezone(%{"tz_static" => timezone}), do: timezone
  defp parse_timezone(_params), do: nil

  defp parse_type(%{"type" => "datetime"}), do: DateTime
  defp parse_type(_params), do: Date

  defp parse_date_field(%{"start" => iso}, Date), do: form_field(:start_date, Date.from_iso8601!(iso))
  defp parse_date_field(%{"start" => iso}, _type), do: form_field(:start_date, parse_datetime!(iso))
  defp parse_date_field(_params, _type), do: form_field(:start_date, nil)

  defp parse_end_date_field(params, type) do
    if Map.has_key?(params, "range") do
      case {Map.get(params, "end"), type} do
        {nil, _} -> form_field(:end_date, nil)
        {iso, Date} -> form_field(:end_date, Date.from_iso8601!(iso))
        {iso, _} -> form_field(:end_date, parse_datetime!(iso))
      end
    end
  end

  # `?tz=<zone>` and `?tf=24h` stand in for a user's preferences, as Portal hands them to the picker: the English short
  # date with its fields padded, a 12 or 24-hour time with seconds, and their timezone.
  defp parse_preferences(params) when is_map_key(params, "tz") or is_map_key(params, "tf") do
    %{
      date_format: "MM/dd/yy",
      time_format: if(params["tf"] == "24h", do: "HH:mm:ss", else: "hh:mm:ss aa"),
      timezone: Map.get(params, "tz", "Etc/UTC")
    }
  end

  defp parse_preferences(_params), do: %{}

  # The preferred timezone stands in for a missing one, or for a timezone field holding no timezone.
  defp preferred_timezone(nil, preferences), do: preferences[:timezone]

  defp preferred_timezone(%Phoenix.HTML.FormField{value: value} = field, %{timezone: timezone}),
    do: if(TzExtra.time_zone_id_exists?(value), do: field, else: %{field | value: timezone})

  defp preferred_timezone(timezone, _preferences), do: timezone

  @impl true
  def handle_event("set_start_date", %{"value" => iso}, socket) do
    {:noreply, assign(socket, :date_field, form_field(:start_date, Date.from_iso8601!(iso)))}
  end

  def handle_event("set_start_datetime", %{"value" => iso}, socket) do
    {:noreply, assign(socket, :date_field, form_field(:start_date, parse_datetime!(iso)))}
  end

  def handle_event("set_end_date", %{"value" => iso}, socket) do
    {:noreply, assign(socket, :end_date_field, form_field(:end_date, Date.from_iso8601!(iso)))}
  end

  def handle_event("enable_range", _params, socket) do
    {:noreply, assign(socket, :end_date_field, form_field(:end_date, nil))}
  end

  def handle_event("noop", _params, socket) do
    {:noreply, socket}
  end

  # Stands in for a caller that owns the timezone: the picker's select and hidden inputs are ordinary inputs of this
  # form, so a change lands here and is put straight back into the fields.
  def handle_event("change", params, socket) do
    {:noreply,
     socket
     |> assign(:timezone, form_field(:timezone, get_in(params, ["test", "timezone"])))
     |> assign(:date_field, form_field(:start_date, submitted_datetime(params, "start_date", socket.assigns.date_field)))
     |> then(fn socket ->
       if socket.assigns.end_date_field do
         end_value = submitted_datetime(params, "end_date", socket.assigns.end_date_field)

         assign(socket, :end_date_field, form_field(:end_date, end_value))
       else
         socket
       end
     end)}
  end

  # Like a changeset cast: text that is not a datetime stays as the field's raw value, with an error.
  defp submitted_datetime(params, field, current) do
    case get_in(params, ["test", field]) do
      nil ->
        current.value

      "" ->
        nil

      text ->
        case DateTime.from_iso8601(text) do
          {:ok, datetime, _offset} -> datetime
          {:error, _reason} -> text
        end
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.form for={to_form(%{})} id="picker-form" phx-change="change">
      <LiveDatePicker.date_picker
        id="test-date-picker"
        type={@type}
        date_field={@date_field}
        end_date_field={@end_date_field}
        current_date={@current_date}
        date_format={@preferences[:date_format]}
        time_format={@preferences[:time_format]}
        timezone={@timezone}
        seconds={@seconds}
        min={@min}
        max={@max}
      />
    </.form>
    """
  end

  defp form_field(name, value) when is_atom(name) do
    errors = if name in [:start_date, :end_date] and is_binary(value), do: [{name, {"is invalid", []}}], else: []
    Phoenix.Component.to_form(%{Atom.to_string(name) => value}, as: :test, errors: errors)[name]
  end

  defp parse_datetime!(iso) do
    {:ok, dt, _offset} = DateTime.from_iso8601(iso)
    dt
  end
end
