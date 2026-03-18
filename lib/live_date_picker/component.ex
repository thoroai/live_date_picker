defmodule LiveDatePicker.Component do
  @moduledoc false
  use Phoenix.LiveComponent
  use Gettext, backend: LiveDatePicker.Gettext

  import LiveDatePicker.ClassUtils

  alias Phoenix.HTML.FormField
  alias Phoenix.LiveView.JS
  alias Phoenix.LiveView.Socket

  @typep partial_time :: %{
           hour: integer() | nil,
           minute: integer() | nil,
           second: integer() | nil,
           meridiem: :am | :pm | nil
         }

  @military_time [:h23, :h24]
  @etc_utc "Etc/UTC"
  @take_attrs [
                :id,
                :type,
                :style,
                :timezone,
                :week_starts,
                :date_placeholder,
                :end_date_placeholder,
                :hour_format,
                :format_month_year,
                :format_week_day,
                :format_day,
                :format_input,
                :selection_padding
              ] ++ LiveDatePicker.ClassUtils.class_attrs()

  @impl true
  def mount(socket) do
    {:ok, assign(socket, selecting_end_date?: false)}
  end

  @impl true
  def update(assigns, socket) do
    date_field = assigns.date_field
    current_date = assigns.current_date
    end_date_field = assigns[:end_date_field]
    end_date_value = get_in(assigns, [:end_date_field, :value])

    {:ok,
     socket
     |> assign(Map.take(assigns, @take_attrs))
     |> assign(:military_time?, assigns.hour_format in @military_time)
     |> assign(:date_field, date_field)
     |> assign(:end_date_field, end_date_field)
     |> assign_calendar(current_date)
     |> update(:today, fn today ->
       if Date.compare(today, current_date) == :eq, do: today, else: current_date
     end)
     |> assign(
       :selecting_end_date?,
       not is_nil(end_date_field) and not is_nil(date_field.value) and is_nil(end_date_value)
     )
     |> assign_selected_date(
       get_date(assigns.date_field.value, assigns.timezone),
       get_date(end_date_value, assigns.timezone)
     )
     |> assign_selected_time(
       :selected_start_time,
       get_time(assigns.date_field.value, assigns.timezone)
     )
     |> assign_selected_time(:selected_end_time, get_time(end_date_value, assigns.timezone))
     |> commit_field_value(:date_field)
     |> commit_field_value(:end_date_field)}
  end

  @impl true
  def handle_event("next_month", _params, socket) do
    {:noreply, assign_calendar(socket, Date.shift(socket.assigns.current_date, month: 1))}
  end

  def handle_event("prev_month", _params, socket) do
    {:noreply, assign_calendar(socket, Date.shift(socket.assigns.current_date, month: -1))}
  end

  def handle_event("goto_today", _params, socket) do
    {:noreply, assign_calendar(socket, socket.assigns.today)}
  end

  def handle_event(
        "select_date",
        %{"value" => date},
        %Socket{assigns: %{end_date_field: %FormField{}, selecting_end_date?: true}} = socket
      ) do
    end_date = Date.from_iso8601!(date)
    start_date = socket.assigns.selected_date_range.first

    {:noreply,
     socket
     |> assign_selected_date(start_date, end_date)
     |> maybe_notify_form_change(:end_date_field)
     |> assign(:selecting_end_date?, false)}
  end

  def handle_event("select_date", %{"value" => date}, %Socket{} = socket) do
    start_date = Date.from_iso8601!(date)

    {:noreply,
     socket
     |> assign_selected_date(start_date)
     |> maybe_notify_form_change(:date_field)
     |> assign(:selecting_end_date?, not is_nil(socket.assigns.end_date_field))}
  end

  def handle_event("select_time", %{"unit" => "meridiem"} = params, socket) do
    field = params |> Map.fetch!("field") |> String.to_existing_atom()
    selected_time_key = field_key_to_selected_time_key(field)
    meridiem = params |> Map.fetch!("value") |> String.to_existing_atom()

    selected_time =
      socket.assigns
      |> Map.fetch!(selected_time_key)
      |> Map.put(:meridiem, meridiem)

    {:noreply,
     socket
     |> assign(selected_time_key, selected_time)
     |> maybe_notify_form_change(field)}
  end

  def handle_event("select_time", params, %Socket{} = socket) do
    field = params |> Map.fetch!("field") |> String.to_existing_atom()
    selected_time_key = field_key_to_selected_time_key(field)
    selected_time = Map.fetch!(socket.assigns, selected_time_key)

    unit = params |> Map.fetch!("unit") |> String.to_existing_atom()

    value =
      case Map.fetch!(params, "value") do
        "" when unit == :hour -> hour_format_min(socket.assigns.hour_format)
        "" -> 0
        int_str -> String.to_integer(int_str)
      end

    {:noreply,
     socket
     |> assign(selected_time_key, Map.put(selected_time, unit, value))
     |> maybe_notify_form_change(field)}
  end

  def handle_event("clear", _params, socket) do
    {:noreply,
     socket
     |> assign_selected_date(nil)
     |> assign_selected_time(:selected_start_time, nil)
     |> assign_selected_time(:selected_end_time, nil)
     |> maybe_notify_form_change(:date_field)
     |> maybe_notify_form_change(:end_date_field)}
  end

  @spec maybe_notify_form_change(Socket.t(), :date_field | :end_date_field) :: Socket.t()
  defp maybe_notify_form_change(%Socket{} = socket, field) do
    case commit_field_value(socket, field) do
      %Socket{assigns: %{^field => nil}} ->
        socket

      %Socket{assigns: %{^field => %FormField{id: id}}} = socket ->
        if changed?(socket, field_to_input_value_key(field)) do
          push_event(socket, "notify_changed", %{id: socket.assigns.id, field: "##{id}"})
        else
          socket
        end
    end
  end

  @spec commit_field_value(Socket.t(), :date_field | :end_date_field) :: Socket.t()
  defp commit_field_value(%Socket{assigns: %{type: Date}} = socket, field) do
    selected_date = get_selected_date(socket, field)
    input_key = field_to_input_key(field)
    value_key = field_to_input_value_key(field)

    socket
    |> assign(input_key, selected_date)
    |> assign(value_key, selected_date)
  end

  defp commit_field_value(%Socket{assigns: %{type: DateTime}} = socket, field) do
    selected_date = get_selected_date(socket, field)
    selected_time = get_selected_time(socket, field)

    partial_input? =
      Enum.any?(
        [selected_date, selected_time.hour, selected_time.minute, selected_time.second],
        &is_nil(&1)
      )

    meridiem_not_selected? = not socket.assigns.military_time? and is_nil(selected_time.meridiem)

    {normalized_value, normalized_input} =
      if partial_input? or meridiem_not_selected? do
        {nil, nil}
      else
        time =
          selected_time.hour
          |> shift_from_hour_format(socket.assigns.hour_format, selected_time.meridiem)
          |> Time.new!(selected_time.minute, selected_time.second)

        datetime = DateTime.new!(selected_date, time, socket.assigns.timezone)
        {DateTime.shift_zone!(datetime, @etc_utc), datetime}
      end

    input_key = field_to_input_key(field)
    value_key = field_to_input_value_key(field)

    socket
    |> assign(input_key, normalized_input)
    |> assign(value_key, normalized_value)
  end

  @spec assign_calendar(Socket.t(), Date.t()) :: Socket.t()
  defp assign_calendar(%Socket{} = socket, %Date{} = date) do
    month_start = Date.beginning_of_month(date)
    month_end = Date.end_of_month(date)
    calendar_start = Date.beginning_of_week(month_start, socket.assigns.week_starts)
    calendar_end = Date.end_of_week(month_end, socket.assigns.week_starts)
    days = calendar_start |> Date.range(calendar_end) |> Enum.map(& &1)

    socket
    |> assign(
      current_date: date,
      month_start: month_start,
      month_end: month_end,
      calendar_start: calendar_start,
      calendar_end: calendar_end,
      days: days
    )
    |> assign_new(:week_days, fn ->
      Date.range(calendar_start, Date.end_of_week(calendar_start, socket.assigns.week_starts))
    end)
    |> assign_new(:today, fn -> date end)
  end

  @spec assign_selected_date(Socket.t(), Date.t() | nil, Date.t() | nil) :: Socket.t()
  defp assign_selected_date(socket, start_date, nil), do: assign_selected_date(socket, start_date)

  defp assign_selected_date(socket, %Date{} = start_date, %Date{} = end_date) do
    date_range =
      if Date.before?(end_date, start_date) do
        Date.range(end_date, start_date)
      else
        Date.range(start_date, end_date)
      end

    assign(socket, :selected_date_range, date_range)
  end

  @spec assign_selected_date(Socket.t(), Date.t() | nil) :: Socket.t()
  defp assign_selected_date(socket, nil) do
    assign(socket, :selected_date_range, nil)
  end

  defp assign_selected_date(socket, %Date{} = date) do
    assign(socket, :selected_date_range, Date.range(date, date))
  end

  @spec assign_selected_time(Socket.t(), atom(), Time.t() | nil) :: Socket.t()
  defp assign_selected_time(socket, field, nil) do
    assign(socket, field, %{hour: nil, minute: nil, second: nil, meridiem: nil})
  end

  defp assign_selected_time(socket, field, %Time{} = time) do
    {hour, meridiem} = shift_to_hour_format(time.hour, socket.assigns.hour_format)

    assign(socket, field, %{
      hour: hour,
      minute: time.minute,
      second: time.second,
      meridiem: meridiem
    })
  end

  # Access & utilities

  @spec get_selected_date(Socket.t(), :date_field | :end_date_field) :: Date.t() | nil
  defp get_selected_date(socket, :date_field), do: get_in(socket.assigns.selected_date_range.first)
  defp get_selected_date(socket, :end_date_field), do: get_in(socket.assigns.selected_date_range.last)

  @spec get_selected_time(Socket.t(), :date_field | :end_date_field) :: partial_time() | nil
  defp get_selected_time(socket, :date_field), do: socket.assigns.selected_start_time
  defp get_selected_time(socket, :end_date_field), do: socket.assigns.selected_end_time

  @spec get_date(date, String.t()) :: nil when date: nil
  @spec get_date(Date.t() | DateTime.t(), String.t()) :: Date.t()
  defp get_date(nil, _timezone), do: nil
  defp get_date(%Date{} = date, _timezone), do: date

  defp get_date(%DateTime{} = date, timezone), do: date |> DateTime.shift_zone!(timezone) |> DateTime.to_date()

  @spec get_time(time, String.t()) :: nil when time: Date.t() | nil
  @spec get_time(DateTime.t(), String.t()) :: Time.t()
  defp get_time(nil, _timezone), do: nil
  defp get_time(%Date{}, _timezone), do: nil

  defp get_time(%DateTime{} = date, timezone), do: date |> DateTime.shift_zone!(timezone) |> DateTime.to_time()

  @typep hour_format :: :h11 | :h12 | :h23 | :h23
  # CLDR symbol=kk; format=:h24; range=starts at 24 - ends at 23 (1 - 24)
  # CLDR symbol=HH; format=:h23; range=starts at 00 - ends at 23 (0 - 23)
  # CLDR symbol=KK; format=:h11; range=am/pm start at 00 - ends at 11 (0 - 11)
  # CLDR symbol=hh; format=:h12; range=am/pm start at 12 - ends at 11 (1 - 12)

  # Converts an Elixir DateTime hour (which starts at 0 and ends at 23) to the supplied hour format.
  @spec shift_to_hour_format(hour :: non_neg_integer(), format :: hour_format()) ::
          {non_neg_integer(), :am | :pm | nil}
  defp shift_to_hour_format(hour, :h12) when hour in [0, 12], do: {12, (hour == 0 && :am) || :pm}

  defp shift_to_hour_format(hour, hour_format) when hour_format in [:h11, :h12] and hour < 12, do: {hour, :am}

  defp shift_to_hour_format(hour, hour_format) when hour_format in [:h11, :h12], do: {hour - 12, :pm}

  defp shift_to_hour_format(0, :h24), do: {24, nil}
  defp shift_to_hour_format(hour, hour_format) when hour_format in [:h23, :h24], do: {hour, nil}

  # Converts an hour formatted hour back to a valid Elixir Time hour.
  @spec shift_from_hour_format(
          hour :: non_neg_integer(),
          format :: hour_format(),
          :am | :pm | nil
        ) :: non_neg_integer()
  defp shift_from_hour_format(24, :h24, _meridiem), do: 0
  defp shift_from_hour_format(12, :h12, :am), do: 0
  defp shift_from_hour_format(12, :h12, :pm), do: 12

  defp shift_from_hour_format(hour, hour_format, :pm) when hour_format in [:h11, :h12], do: hour + 12

  defp shift_from_hour_format(hour, _hour_format, _meridiem), do: hour

  defp hour_format_min(hour_format) when hour_format in [:h24, :h12], do: 1
  defp hour_format_min(hour_format) when hour_format in [:h23, :h11], do: 0

  defp hour_format_max(:h11), do: 11
  defp hour_format_max(:h12), do: 12
  defp hour_format_max(:h24), do: 24
  defp hour_format_max(:h23), do: 23

  defp field_key_to_selected_time_key(:date_field), do: :selected_start_time
  defp field_key_to_selected_time_key(:end_date_field), do: :selected_end_time

  defp field_to_input_key(:date_field), do: :date_field_input
  defp field_to_input_key(:end_date_field), do: :end_date_field_input
  defp field_to_input_value_key(:date_field), do: :date_field_value
  defp field_to_input_value_key(:end_date_field), do: :end_date_field_value

  #### Class & Format Helpers

  @spec in_date_range?(Date.t(), Date.t(), Date.t()) :: boolean()
  defp in_date_range?(date, start_date, end_date) do
    start_date = Date.add(start_date, -1)
    end_date = Date.add(end_date, 1)
    Date.after?(date, start_date) and Date.before?(date, end_date)
  end

  @spec selection_padding(Date.t(), Date.t() | nil, Date.t() | nil) :: [String.t()] | nil
  defp selection_padding(_date, nil, _end_date), do: nil

  defp selection_padding(_date, start_date, start_date), do: nil

  defp selection_padding(date, start_date, end_date) do
    [
      in_date_range?(date, Date.add(start_date, 1), Date.add(end_date, -1)) && "px-0",
      Date.compare(date, start_date) == :eq && "pr-0",
      Date.compare(date, end_date) == :eq && "pl-0"
    ]
  end

  @spec selection_class(Date.t(), Date.t() | nil, Date.t() | nil) :: [String.t()] | nil
  defp selection_class(_date, nil, _end_date), do: nil

  defp selection_class(date, start_date, end_date) do
    [
      in_date_range?(date, start_date, end_date) &&
        "bg-blue-300 !text-white dark:bg-slate-400 dark:!text-black",
      Date.compare(date, start_date) == :eq && "rounded-l-full text-left",
      Date.compare(date, end_date) == :eq && "rounded-r-full text-right"
    ]
  end

  # Aiding components

  attr(:time_class, :any, default: nil)
  attr(:field, :atom, required: true, values: [:date_field, :end_date_field])
  attr(:selected, :map, required: true)
  attr(:hour_format, :atom, required: true)
  attr(:military_time?, :boolean, required: true)
  attr(:myself, :any)

  defp time_picker(assigns) do
    ~H"""
    <div class="grid grid-rows-[repeat(1,max-content)] grid-cols-[repeat(6,max-content)] items-center text-center">
      <input
        class={@time_class}
        type="text"
        value={@selected.hour && String.pad_leading("#{@selected.hour}", 2, "0")}
        placeholder="00"
        maxlength="2"
        data-unit={:hour}
        data-field={@field}
        data-min={hour_format_min(@hour_format)}
        data-max={hour_format_max(@hour_format)}
        phx-debounce="blur"
        phx-targert={@myself}
      />
      <span>:</span>
      <input
        class={@time_class}
        type="text"
        value={@selected.minute && String.pad_leading("#{@selected.minute}", 2, "0")}
        placeholder="00"
        maxlength="2"
        data-unit={:minute}
        data-field={@field}
        data-min={0}
        data-max={59}
        phx-debounce="blur"
        phx-targert={@myself}
      />
      <span>:</span>
      <input
        class={@time_class}
        type="text"
        value={@selected.second && String.pad_leading("#{@selected.second}", 2, "0")}
        placeholder="00"
        maxlength="2"
        data-unit={:second}
        data-field={@field}
        data-min={0}
        data-max={59}
        phx-debounce="blur"
        phx-targert={@myself}
      />
      <span :if={not @military_time?}>
        <button
          type="button"
          class={[
            @time_class,
            (@selected.meridiem == :am && "opacity-100 font-extrabold") || "opacity-50"
          ]}
          value={:am}
          phx-click="select_time"
          phx-value-unit={:meridiem}
          phx-value-field={@field}
          phx-target={@myself}
        >
          {gettext("AM")}
        </button>
        <button
          type="button"
          class={[
            @time_class,
            (@selected.meridiem == :pm && "opacity-100 font-extrabold") || "opacity-50"
          ]}
          value={:pm}
          phx-click="select_time"
          phx-value-unit={:meridiem}
          phx-value-field={@field}
          phx-target={@myself}
        >
          {gettext("PM")}
        </button>
      </span>
    </div>
    """
  end
end
