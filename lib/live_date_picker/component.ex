defmodule LiveDatePicker.Component do
  @moduledoc false
  use Phoenix.LiveComponent
  use Gettext, backend: LiveDatePicker.Gettext

  alias LiveDatePicker.Pattern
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
  @week_starts :sunday
  @etc_utc "Etc/UTC"

  @impl true
  def mount(socket) do
    socket
    |> assign(editing: :start, invalid: %{})
    |> ok_tuple()
  end

  @impl true
  def update(assigns, socket) do
    date_field = assigns.date_field
    end_date_field = assigns[:end_date_field]
    form_start_changed? = form_changed?(socket, assigns, :date_field)
    form_end_changed? = form_changed?(socket, assigns, :end_date_field)

    timezone_changed? =
      Map.has_key?(socket.assigns, :timezone) and timezone(assigns) != timezone(socket.assigns)

    socket
    |> assign(:id, assigns.id)
    # A new value from the form, such as a preset, replaces the invalid text typed over the old one.
    |> update(
      :invalid,
      &Map.drop(&1, for({bound, true} <- [start: form_start_changed?, end: form_end_changed?], do: bound))
    )
    |> assign(
      Map.take(assigns, [
        :type,
        :timezone,
        :required,
        :date_placeholder,
        :end_date_placeholder,
        :hour_format,
        :format_month_year,
        :format_week_day,
        :format_day,
        :display_pattern,
        :seconds?,
        :min,
        :max,
        :timezone_select
      ])
    )
    |> then(&if(changed?(&1, :display_pattern), do: assign_typing(&1), else: &1))
    |> assign_limit_dates()
    |> assign(:military_time?, assigns.hour_format in @military_time)
    |> assign(:date_field, date_field)
    |> assign(:end_date_field, end_date_field)
    |> update_calendar_state(assigns)
    |> update_selection_state(assigns, form_start_changed?, form_end_changed?)
    |> if(timezone_changed? and not form_start_changed?, do: &maybe_notify_form_change/2, else: &commit_field_value/2).(
      :date_field
    )
    |> if(timezone_changed? and not form_end_changed?, do: &maybe_notify_form_change/2, else: &commit_field_value/2).(
      :end_date_field
    )
    |> ok_tuple()
  end

  # Derives what typing into the inputs needs from the display pattern: the pattern a user types (weekday and era
  # left out), the month and AM/PM names in the current locale, and the client mask's spec.
  @spec assign_typing(Socket.t()) :: Socket.t()
  defp assign_typing(socket) do
    edit_parts = socket.assigns.display_pattern |> Pattern.parts() |> Pattern.editable()

    names = %{
      months:
        Map.new(
          [3, 4],
          &{&1, Enum.map(1..12, fn m -> format_value(Date.new!(2000, m, 1), String.duplicate("M", &1)) end)}
        ),
      meridiems: Enum.map([~T[09:00:00], ~T[21:00:00]], &format_value(DateTime.new!(~D[2000-01-01], &1), "a"))
    }

    label = &field_label(&1, &2, names)

    assign(socket,
      typeable?: Pattern.typeable?(edit_parts),
      edit_parts: edit_parts,
      edit_pattern: Pattern.to_pattern(edit_parts),
      typing_names: names,
      # shortcut: the mask's year is set when the pattern is, so a page open across New Year reads short years a year
      # off from the server until it reloads; recompute it per render if that ever matters.
      mask_spec: edit_parts |> Pattern.mask_spec(names, label, local_today(socket.assigns)) |> JSON.encode!(),
      format_hint: Pattern.hint(edit_parts, label)
    )
  end

  defp field_label(:year, "yy", _names), do: gettext("YY")
  defp field_label(:year, _run, _names), do: gettext("YYYY")
  defp field_label(:month, run, _names) when byte_size(run) >= 3, do: gettext("Month")
  defp field_label(:month, _run, _names), do: gettext("MM")
  defp field_label(:day, _run, _names), do: gettext("DD")
  defp field_label(:hour, _run, _names), do: gettext("hh")
  defp field_label(:minute, _run, _names), do: gettext("mm")
  defp field_label(:second, _run, _names), do: gettext("ss")
  defp field_label(:meridiem, _run, names), do: Enum.join(names.meridiems, "/")

  # Far longer than any date pattern: longer text is not kept or parsed, as it can only come from outside the hook.
  @max_typed_length 100

  @impl true
  def handle_event("type_date", %{"text" => text}, socket) when byte_size(text) > @max_typed_length,
    do: {:reply, %{valid: false}, socket}

  def handle_event("type_date", %{"bound" => bound, "text" => text}, socket) when bound in ["start", "end"] do
    bound = String.to_existing_atom(bound)
    {_date_key, _time_key, field} = bound_keys(bound)

    # The reply tells the hook whether the text was taken, so it moves on to the end input only after a valid start.
    case typed_value(socket, bound, text) do
      {:ok, date, time} ->
        socket =
          socket
          |> clear_invalid(bound)
          |> assign_typed(bound, date, time)
          |> drop_passed_end()
          |> retake_invalid(if bound == :start, do: :end, else: :start)
          |> assign_editing()
          |> assign_calendar(date)
          |> default_unset_times()
          |> maybe_notify_form_change(:date_field)
          |> maybe_notify_form_change(:end_date_field)

        {:reply, %{valid: true}, socket}

      {:error, message} ->
        socket =
          socket
          |> update(:invalid, &Map.put(&1, bound, %{text: text, message: message}))
          |> push_field_change(field)

        {:reply, %{valid: false}, socket}
    end
  end

  def handle_event("cancel_typing", %{"bound" => bound}, socket) when bound in ["start", "end"] do
    socket |> clear_invalid(String.to_existing_atom(bound)) |> noreply_tuple()
  end

  def handle_event("next_month", _params, socket) do
    socket
    |> assign_calendar(Date.shift(socket.assigns.current_date, month: 1))
    |> noreply_tuple()
  end

  def handle_event("prev_month", _params, socket) do
    socket
    |> assign_calendar(Date.shift(socket.assigns.current_date, month: -1))
    |> noreply_tuple()
  end

  # Takes only a year and month the panel offers: any other year can be arbitrarily large, and a calendar on it is slow
  # to build and send. A year keeps the month showing, so a month outside the limits on that year moves to the limit.
  def handle_event("goto_month", %{"year" => year, "month" => month}, socket) do
    %{min_date: min_date, max_date: max_date} = socket.assigns
    years = year_options(min_date, max_date, socket.assigns.today)

    with year when is_integer(year) <- Enum.find(years, &(to_string(&1) == to_string(year))),
         month when is_integer(month) <- Enum.find(1..12, &(to_string(&1) == to_string(month))) do
      month_start = Date.new!(year, month, 1)

      shown =
        cond do
          min_date && Date.before?(Date.end_of_month(month_start), min_date) -> min_date
          max_date && Date.after?(month_start, max_date) -> max_date
          true -> month_start
        end

      socket
      |> assign_calendar(shown)
      |> push_event("scroll_to_current", %{id: socket.assigns.id})
      |> noreply_tuple()
    else
      _invalid -> {:noreply, socket}
    end
  end

  # The hook forwards the timezone select's change, so the values shift before a submit-only form sends them.
  def handle_event(
        "change_timezone",
        %{"timezone" => timezone},
        %Socket{assigns: %{timezone: %FormField{} = field}} = socket
      ) do
    if timezone != field.value and TzExtra.time_zone_id_exists?(timezone) do
      socket
      |> assign(:timezone, %{field | value: timezone})
      |> assign_limit_dates()
      |> maybe_notify_form_change(:date_field)
      |> maybe_notify_form_change(:end_date_field)
      |> noreply_tuple()
    else
      {:noreply, socket}
    end
  end

  def handle_event("goto_today", _params, socket) do
    socket
    |> assign_calendar(socket.assigns.today)
    |> push_event("ping_today", %{id: socket.assigns.id})
    |> noreply_tuple()
  end

  def handle_event("select_date", %{"value" => date}, %Socket{} = socket) do
    with {:ok, day} <- Date.from_iso8601(date),
         false <- out_of_range?(day, socket.assigns.min_date, socket.assigns.max_date) do
      picked = if socket.assigns.end_date_field && socket.assigns.editing == :end, do: :end, else: :start

      socket
      |> clear_invalid(picked)
      |> select_day(day)
      |> retake_invalid(if picked == :start, do: :end, else: :start)
      |> assign_editing()
      |> default_unset_times()
      |> maybe_notify_form_change(:date_field)
      |> maybe_notify_form_change(:end_date_field)
      |> noreply_tuple()
    else
      _invalid_or_out_of_range -> {:noreply, socket}
    end
  end

  def handle_event("edit_bound", %{"bound" => bound}, socket) when bound in ["start", "end"] do
    bound = String.to_existing_atom(bound)
    {date_key, _time_key, _field} = bound_keys(bound)

    socket
    |> assign(:editing, bound)
    |> then(&if(date = &1.assigns[date_key], do: assign_calendar(&1, date), else: &1))
    |> noreply_tuple()
  end

  def handle_event("clear_bound", %{"bound" => bound}, socket) when bound in ["start", "end"] do
    bound = String.to_existing_atom(bound)
    {date_key, time_key, field} = bound_keys(bound)

    socket
    |> clear_invalid(bound)
    |> assign(date_key, nil)
    |> assign_selected_time(time_key, nil)
    |> assign(:editing, bound)
    |> maybe_notify_form_change(field)
    |> noreply_tuple()
  end

  def handle_event("select_time", %{"unit" => "meridiem"} = params, socket) do
    field = params |> Map.fetch!("field") |> String.to_existing_atom()
    selected_time_key = field_key_to_selected_time_key(field)
    meridiem = params |> Map.fetch!("value") |> String.to_existing_atom()

    selected_time =
      socket.assigns
      |> Map.fetch!(selected_time_key)
      |> Map.put(:meridiem, meridiem)
      |> drop_hidden_seconds(field, socket.assigns.seconds?)

    socket
    |> assign(selected_time_key, selected_time)
    |> maybe_notify_form_change(field)
    |> noreply_tuple()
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

    socket
    |> assign(
      selected_time_key,
      selected_time |> Map.put(unit, value) |> drop_hidden_seconds(field, socket.assigns.seconds?)
    )
    |> maybe_notify_form_change(field)
    |> noreply_tuple()
  end

  def handle_event("quick_time", %{"field" => field, "time" => time}, socket)
      when field in ["date_field", "end_date_field"] and time in ["start_of_day", "now", "end_of_day"] do
    field = String.to_existing_atom(field)

    socket
    |> assign_selected_time(
      field_key_to_selected_time_key(field),
      quick_time(time, timezone(socket), socket.assigns.seconds?)
    )
    |> maybe_notify_form_change(field)
    |> noreply_tuple()
  end

  def handle_event("clear", _params, socket) do
    socket
    |> clear_invalid(:start)
    |> clear_invalid(:end)
    |> assign(selected_start_date: nil, selected_end_date: nil, editing: :start)
    |> assign_selected_time(:selected_start_time, nil)
    |> assign_selected_time(:selected_end_time, nil)
    |> maybe_notify_form_change(:date_field)
    |> maybe_notify_form_change(:end_date_field)
    |> noreply_tuple()
  end

  # Whether the caller's form gave `field` a new value. Text from the form is what this picker hands it for invalid
  # text, and nil beside invalid text is a caller that could not cast it, so both keep the last valid value.
  @spec form_changed?(Socket.t(), map(), :date_field | :end_date_field) :: boolean()
  defp form_changed?(socket, assigns, field) do
    value = get_in(assigns, [field, :value])
    bound = if field == :date_field, do: :start, else: :end
    unread_invalid? = is_binary(value) or (is_nil(value) and is_map_key(socket.assigns.invalid, bound))

    not Map.has_key?(socket.assigns, field) or
      (not unread_invalid? and not same_value?(value, get_in(socket.assigns, [field, :value])))
  end

  @spec update_calendar_state(Socket.t(), map()) :: Socket.t()
  defp update_calendar_state(socket, assigns) do
    if assigns.current_date == Map.get(socket.assigns, :parent_current_date) do
      socket
    else
      socket
      |> assign(:parent_current_date, assigns.current_date)
      |> assign_calendar(assigns.current_date)
      |> update(:today, &clamp_today(&1, assigns.current_date))
    end
  end

  @spec clamp_today(Date.t(), Date.t()) :: Date.t()
  defp clamp_today(today, current_date) do
    if Date.compare(today, current_date) == :eq, do: today, else: current_date
  end

  @spec update_selection_state(Socket.t(), map(), boolean(), boolean()) :: Socket.t()
  defp update_selection_state(socket, assigns, form_start_changed?, form_end_changed?) do
    start_value = assigns.date_field.value
    end_value = get_in(assigns, [:end_date_field, :value])
    timezone = timezone(assigns)

    socket
    |> then(fn socket ->
      if form_start_changed? do
        socket
        |> assign(:selected_start_date, get_date(start_value, timezone))
        |> assign_selected_time(:selected_start_time, get_time(start_value, timezone))
      else
        socket
      end
    end)
    |> then(fn socket ->
      if form_end_changed? do
        socket
        |> assign(:selected_end_date, get_date(end_value, timezone))
        |> assign_selected_time(:selected_end_time, get_time(end_value, timezone))
      else
        socket
      end
    end)
    |> order_bounds()
    |> then(&if(form_start_changed? or form_end_changed?, do: assign_editing(&1), else: &1))
  end

  # Edits whichever bound is still missing, and nothing once both are set, so a finished range shows no preview and
  # the next day click starts a fresh one. Clicking an input is the way to edit a bound of a finished range.
  @spec assign_editing(Socket.t()) :: Socket.t()
  defp assign_editing(%Socket{assigns: assigns} = socket) do
    editing =
      cond do
        is_nil(assigns.end_date_field) or is_nil(assigns.selected_start_date) -> :start
        is_nil(assigns.selected_end_date) -> :end
        true -> nil
      end

    assign(socket, :editing, editing)
  end

  # Drops the invalid text kept for `bound`, and tells the form its value is back to the last valid one.
  @spec clear_invalid(Socket.t(), :start | :end) :: Socket.t()
  defp clear_invalid(%Socket{assigns: %{invalid: invalid}} = socket, bound) when is_map_key(invalid, bound) do
    {_date_key, _time_key, field} = bound_keys(bound)
    socket |> update(:invalid, &Map.delete(&1, bound)) |> push_field_change(field)
  end

  defp clear_invalid(socket, _bound), do: socket

  @spec assign_typed(Socket.t(), :start | :end, Date.t(), partial_time() | nil) :: Socket.t()
  defp assign_typed(socket, bound, date, time) do
    {date_key, time_key, _field} = bound_keys(bound)
    socket |> assign(date_key, date) |> then(&if(time, do: assign(&1, time_key, time), else: &1))
  end

  # Reads `bound`'s rejected text again, as the other bound typed since may have put it back in order.
  @spec retake_invalid(Socket.t(), :start | :end) :: Socket.t()
  defp retake_invalid(%Socket{assigns: %{invalid: invalid}} = socket, bound) when is_map_key(invalid, bound) do
    %{text: text} = invalid[bound]

    case typed_value(socket, bound, text) do
      {:ok, date, time} -> socket |> clear_invalid(bound) |> assign_typed(bound, date, time)
      {:error, message} -> update(socket, :invalid, &Map.put(&1, bound, %{text: text, message: message}))
    end
  end

  defp retake_invalid(socket, _bound), do: socket

  # Tells the caller's form a hidden input changed, even when the committed value did not (the input carried typed
  # text in between).
  @spec push_field_change(Socket.t(), :date_field | :end_date_field) :: Socket.t()
  defp push_field_change(socket, field) do
    push_event(socket, "notify_changed", %{id: socket.assigns.id, field: "##{Map.fetch!(socket.assigns, field).id}"})
  end

  # Swaps the selected dates when the end precedes the start, so the calendar always reads forwards.
  @spec order_bounds(Socket.t()) :: Socket.t()
  defp order_bounds(
         %Socket{assigns: %{selected_start_date: %Date{} = start_date, selected_end_date: %Date{} = end_date}} = socket
       ) do
    if Date.before?(end_date, start_date),
      do: assign(socket, selected_start_date: end_date, selected_end_date: start_date),
      else: socket
  end

  defp order_bounds(socket), do: socket

  # Sets the bound being edited to `day`, or starts a fresh range when nothing is being edited. A start picked after
  # the end opens the end instead of swapping; an end picked before the start swaps.
  @spec select_day(Socket.t(), Date.t()) :: Socket.t()
  defp select_day(%Socket{assigns: %{end_date_field: nil}} = socket, day), do: assign(socket, :selected_start_date, day)

  defp select_day(%Socket{assigns: %{editing: nil}} = socket, day) do
    socket
    |> assign(selected_start_date: day, selected_end_date: nil)
    |> assign_editing()
  end

  defp select_day(%Socket{assigns: %{editing: :start, selected_end_date: end_date}} = socket, day) do
    if end_date && Date.after?(day, end_date),
      do: socket |> assign(selected_start_date: day, selected_end_date: nil) |> assign_editing(),
      else: socket |> assign(:selected_start_date, day) |> assign_editing()
  end

  defp select_day(%Socket{assigns: %{editing: :end, selected_start_date: start_date}} = socket, day) do
    if start_date && Date.before?(day, start_date),
      do: socket |> assign(selected_start_date: day, selected_end_date: start_date) |> assign_editing(),
      else: socket |> assign(:selected_end_date, day) |> assign_editing()
  end

  @spec bound_keys(:start | :end) ::
          {:selected_start_date | :selected_end_date, :selected_start_time | :selected_end_time,
           :date_field | :end_date_field}
  defp bound_keys(:start), do: {:selected_start_date, :selected_start_time, :date_field}
  defp bound_keys(:end), do: {:selected_end_date, :selected_end_time, :end_date_field}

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
    time = to_time(get_selected_time(socket, field), socket.assigns)

    {normalized_value, normalized_input} =
      if is_nil(selected_date) or is_nil(time) do
        {nil, nil}
      else
        picked_datetime =
          case DateTime.new(selected_date, time, timezone(socket)) do
            {:ok, datetime} -> datetime
            {:ambiguous, first_datetime, _second_datetime} -> first_datetime
            {:gap, _just_before, just_after} -> just_after
          end

        datetime =
          picked_datetime
          |> clamp(socket.assigns.min, socket.assigns.max)
          |> DateTime.shift_zone!(timezone(socket))

        {DateTime.shift_zone!(datetime, @etc_utc), datetime}
      end

    input_key = field_to_input_key(field)
    value_key = field_to_input_value_key(field)

    socket
    |> assign(input_key, normalized_input)
    |> assign(value_key, normalized_value)
    |> show_committed_datetime(field, normalized_input)
  end

  # Reads typed text as a date, and a time when the pattern has one. Rejects text that does not fit the pattern, an
  # impossible date or time, a day outside the limits, and a value that passes the other bound.
  @spec typed_value(Socket.t(), :start | :end, String.t()) ::
          {:ok, Date.t(), partial_time() | nil} | {:error, String.t()}
  defp typed_value(%Socket{assigns: assigns}, bound, text) do
    with {:ok, parsed} <- parse_typed(text, assigns),
         {:ok, date} <- typed_date(parsed),
         :ok <- within_limits(date, assigns),
         {:ok, time} <- typed_time(parsed, bound, assigns),
         :ok <- within_other_bound(bound, date, time, assigns) do
      {:ok, date, time}
    end
  end

  # A typed end before the start is rejected, keeping both values where the user typed them. A typed start past the end
  # is taken, and `drop_passed_end/1` starts the range over, as a clicked one does.
  defp within_other_bound(:start, _date, _time, _assigns), do: :ok

  defp within_other_bound(:end, date, time, assigns) do
    if end_order(date, time || assigns.selected_end_time, assigns) == :lt,
      do: {:error, gettext("Must be after the start")},
      else: :ok
  end

  # How an end on `date` at `time` falls against the start.
  defp end_order(date, time, %{selected_start_date: start_date} = assigns) do
    cond do
      is_nil(start_date) -> :eq
      Date.compare(date, start_date) != :eq -> Date.compare(date, start_date)
      true -> compare_times(to_time(time, assigns), to_time(assigns.selected_start_time, assigns))
    end
  end

  defp drop_passed_end(%Socket{assigns: %{selected_end_date: %Date{} = end_date} = assigns} = socket) do
    if end_order(end_date, assigns.selected_end_time, assigns) == :lt,
      do: assign(socket, :selected_end_date, nil),
      else: socket
  end

  defp drop_passed_end(socket), do: socket

  defp compare_times(%Time{} = time, %Time{} = other_time), do: Time.compare(time, other_time)
  defp compare_times(_time, _other_time), do: :eq

  # A selected or typed time as a `Time`, or nil while any of it is unset.
  defp to_time(%{hour: hour, minute: minute, second: second, meridiem: meridiem}, assigns)
       when not is_nil(hour) and not is_nil(minute) and not is_nil(second) do
    if assigns.military_time? or not is_nil(meridiem),
      do: Time.new!(shift_from_hour_format(hour, assigns.hour_format, meridiem), minute, second)
  end

  defp to_time(_time, _assigns), do: nil

  # A date typed without its time is taken too: the bound keeps its time, or gets the time a clicked day would.
  defp parse_typed(text, assigns) do
    Enum.find_value(
      [assigns.edit_parts, date_parts(assigns.edit_parts)],
      {:error, gettext("Enter the date as %{format}", format: assigns.format_hint)},
      fn parts ->
        case Pattern.parse(text, parts, assigns.typing_names, local_today(assigns)) do
          {:ok, %{year: _year, month: _month, day: _day} = parsed} -> {:ok, parsed}
          _no_fit -> nil
        end
      end
    )
  end

  # Today in the picker's timezone, which short years are read near on the server and in the mask alike.
  defp local_today(assigns), do: assigns |> timezone() |> DateTime.now!() |> DateTime.to_date()

  defp date_parts(parts) do
    parts
    |> Enum.take_while(fn {field, _run} -> field not in [:hour, :minute, :second, :meridiem] end)
    |> Enum.reverse()
    |> Enum.drop_while(&match?({:literal, _text}, &1))
    |> Enum.reverse()
  end

  defp typed_date(%{year: year, month: month, day: day}) do
    case Date.new(year, month, day) do
      {:ok, date} -> {:ok, date}
      {:error, _reason} -> {:error, gettext("That date does not exist")}
    end
  end

  defp within_limits(date, assigns) do
    cond do
      assigns.min_date && Date.before?(date, assigns.min_date) ->
        {:error, gettext("Earliest is %{limit}", limit: shown_limit(assigns.min, assigns))}

      assigns.max_date && Date.after?(date, assigns.max_date) ->
        {:error, gettext("Latest is %{limit}", limit: shown_limit(assigns.max, assigns))}

      true ->
        :ok
    end
  end

  defp shown_limit(%DateTime{} = limit, assigns),
    do: limit |> DateTime.shift_zone!(timezone(assigns)) |> format_value(assigns.display_pattern)

  defp shown_limit(%Date{} = limit, assigns), do: format_value(limit, assigns.display_pattern)

  # What a bound's input shows in `pattern`: the invalid text typed into it, kept so the user can see and fix it, or
  # else its value.
  @spec input_text(map(), :start | :end, Date.t() | DateTime.t() | nil, String.t()) :: String.t() | nil
  defp input_text(invalid, bound, value, pattern) do
    case invalid[bound] do
      %{text: text} -> text
      nil -> format_value(value, pattern)
    end
  end

  # What a bound's hidden input hands the form: a value no caller can cast while the bound holds invalid text, rather
  # than the last valid value the user no longer sees, or else the committed value. Not the text itself, which a caller
  # could read where the picker would not, such as an ISO date outside the limits, or one in the wrong timezone.
  defp hidden_value(invalid, bound, _committed) when is_map_key(invalid, bound), do: "invalid"
  defp hidden_value(_invalid, _bound, committed), do: committed

  # The message for a bound's input: what is wrong with the text typed into it, or else the caller's first error for
  # the field.
  defp input_error(invalid, bound, field) do
    case {invalid[bound], shown_errors(field)} do
      {%{message: message}, _errors} -> message
      {nil, [error | _rest]} -> interpolate_error(error)
      {nil, []} -> nil
    end
  end

  # The caller translates its own errors, so only the `%{key}` placeholders are filled in.
  defp interpolate_error({message, opts}) do
    Enum.reduce(opts, message, fn {key, value}, message ->
      String.replace(message, "%{#{key}}", fn _placeholder -> to_string(value) end)
    end)
  end

  # A field's changeset errors, once the user has used it.
  @spec shown_errors(FormField.t()) :: list()
  defp shown_errors(%FormField{errors: errors} = field),
    do: if(Phoenix.Component.used_input?(field), do: errors, else: [])

  # The classes of a visible text input, with an error border while its field shows errors.
  defp input_classes(errors) do
    [
      "block w-full rounded-md bg-base-200 disabled:bg-base-200/50 ring-0 px-3 py-1.5",
      "text-base placeholder:text-base-content/30 sm:text-sm/6 focus:-outline-offset-1 focus:outline-primary-500",
      "disabled:cursor-not-allowed disabled:text-base-content/50",
      if(errors == [],
        do: "border-undertone-100 focus:border-overtone disabled:border-overtone/30",
        else: "border-error-500 disabled:border-error-500/30"
      )
    ]
  end

  defp ok_tuple(socket), do: {:ok, socket}
  defp noreply_tuple(socket), do: {:noreply, socket}

  # A typed time without a seconds field is on the minute: the user named that time, so no end-of-day default applies.
  defp typed_time(%{hour: hour, minute: minute} = parsed, bound, assigns) do
    {hour, meridiem} = same_clock_hour(hour, Map.get(parsed, :meridiem), assigns.hour_format)
    second = Map.get(parsed, :second, 0)

    valid? =
      hour in hour_format_min(assigns.hour_format)..hour_format_max(assigns.hour_format)//1 and minute in 0..59 and
        second in 0..59 and (assigns.military_time? or not is_nil(meridiem))

    time = %{hour: hour, minute: minute, second: second, meridiem: meridiem}

    if valid?,
      do: {:ok, keep_hidden_end_second(time, bound, assigns)},
      else: {:error, gettext("That time does not exist")}
  end

  defp typed_time(_parsed, _bound, _assigns), do: {:ok, nil}

  # An end's hidden :59, which reads as through the minute, stays when the time typed is the one the input showed, as
  # it does for a time edit in `drop_hidden_seconds/3`: a retyped 11:59 PM end keeps the whole minute.
  defp keep_hidden_end_second(time, :end, %{seconds?: false, selected_end_time: %{second: 59} = shown}) do
    if Map.take(shown, [:hour, :minute, :meridiem]) == Map.take(time, [:hour, :minute, :meridiem]),
      do: %{time | second: 59},
      else: time
  end

  defp keep_hidden_end_second(time, _bound, _assigns), do: time

  # A typed hour in the clock's other numbering, as people type midnight on a 12-hour clock as "00 AM", and an afternoon
  # hour on a 24-hour clock, which is PM whatever was typed beside it, as the client mask reads it.
  defp same_clock_hour(0, meridiem, :h12), do: {12, meridiem}
  defp same_clock_hour(12, meridiem, :h11), do: {0, meridiem}
  defp same_clock_hour(0, meridiem, :h24), do: {24, meridiem}
  defp same_clock_hour(hour, _meridiem, format) when format in [:h11, :h12] and hour in 13..23, do: {hour - 12, :pm}
  defp same_clock_hour(hour, meridiem, _hour_format), do: {hour, meridiem}

  @spec format_value(Date.t() | DateTime.t() | nil, String.t()) :: String.t() | nil
  defp format_value(nil, _pattern), do: nil
  defp format_value(%Date{} = date, pattern), do: Localize.Date.to_string!(date, format: pattern)
  defp format_value(%DateTime{} = datetime, pattern), do: Localize.DateTime.to_string!(datetime, format: pattern)

  @spec clamp(DateTime.t(), DateTime.t() | nil, DateTime.t() | nil) :: DateTime.t()
  defp clamp(datetime, min, max) do
    cond do
      min && DateTime.before?(datetime, min) -> min
      max && DateTime.after?(datetime, max) -> max
      true -> datetime
    end
  end

  # Puts the committed datetime back into the calendar and time picker, so a value clamped to `min` or `max` shows as
  # what was committed rather than what was picked.
  @spec show_committed_datetime(Socket.t(), :date_field | :end_date_field, DateTime.t() | nil) :: Socket.t()
  defp show_committed_datetime(socket, _field, nil), do: socket

  defp show_committed_datetime(socket, field, %DateTime{} = datetime) do
    {date_key, time_key, _field} = bound_keys(if field == :date_field, do: :start, else: :end)

    socket
    |> assign(date_key, DateTime.to_date(datetime))
    |> assign_selected_time(time_key, DateTime.to_time(datetime))
  end

  # Whether no day of the month can be picked within the limits.
  @spec month_out_of_range?(integer(), 1..12, Date.t() | nil, Date.t() | nil) :: boolean()
  defp month_out_of_range?(year, month, min_date, max_date) do
    month_start = Date.new!(year, month, 1)

    (not is_nil(min_date) and Date.before?(Date.end_of_month(month_start), min_date)) or
      (not is_nil(max_date) and Date.after?(month_start, max_date))
  end

  @spec month_name(1..12) :: String.t()
  defp month_name(month), do: Localize.Date.to_string!(Date.new!(2000, month, 1), format: "MMMM")

  # The years the month and year panel offers: the limits' years, or 50 years back and 10 ahead of today.
  @spec year_options(Date.t() | nil, Date.t() | nil, Date.t()) :: Range.t()
  defp year_options(min_date, max_date, today) do
    first_year = if min_date, do: min_date.year, else: today.year - 50
    last_year = if max_date, do: max_date.year, else: today.year + 10
    first_year..last_year//1
  end

  @spec out_of_range?(Date.t(), Date.t() | nil, Date.t() | nil) :: boolean()
  defp out_of_range?(day, min_date, max_date) do
    (not is_nil(min_date) and Date.before?(day, min_date)) or (not is_nil(max_date) and Date.after?(day, max_date))
  end

  @spec assign_calendar(Socket.t(), Date.t()) :: Socket.t()
  defp assign_calendar(%Socket{} = socket, %Date{} = date) do
    month_start = Date.beginning_of_month(date)
    month_end = Date.end_of_month(date)
    calendar_start = Date.beginning_of_week(month_start, @week_starts)
    calendar_end = Date.end_of_week(month_end, @week_starts)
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
      Enum.take(days, 7)
    end)
    |> assign_new(:today, fn -> date end)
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

  # Fills the time units left unset on each picked bound, so a picked date commits without typing a time: the start
  # defaults to the start of its day and the end to the end of its day.
  @spec default_unset_times(Socket.t()) :: Socket.t()
  defp default_unset_times(socket) do
    socket
    |> default_unset_time(:selected_start_time, socket.assigns.selected_start_date, ~T[00:00:00])
    |> default_unset_time(:selected_end_time, socket.assigns.selected_end_date, ~T[23:59:59])
  end

  @spec default_unset_time(Socket.t(), :selected_start_time | :selected_end_time, Date.t() | nil, Time.t()) ::
          Socket.t()
  defp default_unset_time(socket, _selected_time_key, nil, _default), do: socket

  defp default_unset_time(socket, selected_time_key, %Date{}, %Time{} = default) do
    {hour, meridiem} = shift_to_hour_format(default.hour, socket.assigns.hour_format)
    defaults = %{hour: hour, minute: default.minute, second: default.second, meridiem: meridiem}

    update(socket, selected_time_key, fn selected_time ->
      Map.merge(defaults, selected_time, fn _unit, default_value, selected_value -> selected_value || default_value end)
    end)
  end

  @spec get_selected_date(Socket.t(), :date_field | :end_date_field) :: Date.t() | nil
  defp get_selected_date(socket, :date_field), do: socket.assigns.selected_start_date
  defp get_selected_date(socket, :end_date_field), do: socket.assigns.selected_end_date

  # The classes marking a day cell's part in the selection. A lone bound, with the other open or not picked yet, is
  # both the first and last day of its own one-day selection.
  @spec selection_classes(Date.t(), Date.t() | nil, Date.t() | nil) :: [String.t() | false]
  defp selection_classes(day, %Date{} = start_date, %Date{} = end_date) do
    [
      day == start_date && "first-date",
      day == end_date && "last-date",
      day in Date.range(start_date, end_date) && "date-in-range"
    ]
  end

  defp selection_classes(day, start_date, end_date) do
    if day == (start_date || end_date), do: ["first-date", "last-date", "date-in-range"], else: []
  end

  # The fixed bound a hovered day previews a range against: the bound not being edited, in a range picker.
  @spec preview_anchor(FormField.t() | nil, :start | :end | nil, Date.t() | nil, Date.t() | nil) :: Date.t() | nil
  defp preview_anchor(nil, _editing, _start_date, _end_date), do: nil
  defp preview_anchor(_end_date_field, nil, _start_date, _end_date), do: nil
  defp preview_anchor(_end_date_field, :start, _start_date, end_date), do: end_date
  defp preview_anchor(_end_date_field, :end, start_date, _end_date), do: start_date

  # Which side of the shown weeks the anchor lies on when it is not shown, so a preview can run off that edge.
  @spec anchor_offscreen(Date.t() | nil, Date.t(), Date.t()) :: String.t() | nil
  defp anchor_offscreen(nil, _calendar_start, _calendar_end), do: nil

  defp anchor_offscreen(anchor, calendar_start, calendar_end) do
    cond do
      Date.before?(anchor, calendar_start) -> "before"
      Date.after?(anchor, calendar_end) -> "after"
      true -> nil
    end
  end

  @spec get_selected_time(Socket.t(), :date_field | :end_date_field) :: partial_time() | nil
  defp get_selected_time(socket, :date_field), do: socket.assigns.selected_start_time
  defp get_selected_time(socket, :end_date_field), do: socket.assigns.selected_end_time

  # The first and last days that can be picked, in the picker's timezone.
  @spec assign_limit_dates(Socket.t()) :: Socket.t()
  defp assign_limit_dates(%Socket{assigns: assigns} = socket) do
    assign(socket, min_date: get_date(assigns.min, timezone(assigns)), max_date: get_date(assigns.max, timezone(assigns)))
  end

  # Compares datetimes as instants to the second, the picker's precision: a caller may hand back the same value in
  # another zone or precision, which must not count as a new value, or a timezone change would move the displayed time.
  @spec same_value?(term(), term()) :: boolean()
  defp same_value?(%DateTime{} = left, %DateTime{} = right),
    do: DateTime.compare(DateTime.truncate(left, :second), DateTime.truncate(right, :second)) == :eq

  defp same_value?(left, right), do: left == right

  @spec timezone(Socket.t() | map()) :: String.t()
  defp timezone(%Socket{assigns: assigns}), do: timezone(assigns)
  defp timezone(%{timezone: %FormField{value: timezone}}), do: timezone
  defp timezone(%{timezone: timezone}) when is_binary(timezone), do: timezone

  # A text value is a raw param an invalid changeset hands back, such as the invalid text this picker handed the form or
  # "" for a cleared bound: it holds no date.
  @spec get_date(date, String.t()) :: nil when date: nil | String.t()
  @spec get_date(Date.t() | DateTime.t(), String.t()) :: Date.t()
  defp get_date(value, _timezone) when is_nil(value) or is_binary(value), do: nil
  defp get_date(%Date{} = date, _timezone), do: date
  defp get_date(%DateTime{} = date, timezone), do: date |> DateTime.shift_zone!(timezone) |> DateTime.to_date()

  @spec get_time(time, String.t()) :: nil when time: Date.t() | String.t() | nil
  @spec get_time(DateTime.t(), String.t()) :: Time.t()
  defp get_time(value, _timezone) when is_nil(value) or is_binary(value), do: nil
  defp get_time(%Date{}, _timezone), do: nil
  defp get_time(%DateTime{} = date, timezone), do: date |> DateTime.shift_zone!(timezone) |> DateTime.to_time()

  @typep hour_format :: :h11 | :h12 | :h23 | :h23
  # CLDR symbol=kk; format=:h24; range=starts at 24 - ends at 23 (1 - 24)
  # CLDR symbol=HH; format=:h23; range=starts at 00 - ends at 23 (0 - 23)
  # CLDR symbol=KK; format=:h11; range=am/pm start at 00 - ends at 11 (0 - 11)
  # CLDR symbol=hh; format=:h12; range=am/pm start at 12 - ends at 11 (1 - 12)

  # Converts an Elixir DateTime hour (which starts at 0 and ends at 23) to the supplied hour format.
  @spec shift_to_hour_format(hour :: non_neg_integer(), format :: hour_format()) :: {non_neg_integer(), :am | :pm | nil}
  defp shift_to_hour_format(hour, :h12) when hour in [0, 12], do: {12, (hour == 0 && :am) || :pm}
  defp shift_to_hour_format(hour, hour_format) when hour_format in [:h11, :h12] and hour < 12, do: {hour, :am}
  defp shift_to_hour_format(hour, hour_format) when hour_format in [:h11, :h12], do: {hour - 12, :pm}
  defp shift_to_hour_format(0, :h24), do: {24, nil}
  defp shift_to_hour_format(hour, hour_format) when hour_format in [:h23, :h24], do: {hour, nil}

  # Converts an hour formatted hour back to a valid Elixir Time hour.
  @spec shift_from_hour_format(hour :: non_neg_integer(), format :: hour_format(), :am | :pm | nil) :: non_neg_integer()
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

  # Aiding components

  # A floating panel toggled by its button, which stays open until clicked away from or toggled.
  attr(:id, :string, required: true)
  attr(:button_id, :string, required: true)
  attr(:root_class, :string, required: true)
  attr(:target, :string, default: nil, doc: "The element the panel is anchored to; defaults to the button.")
  attr(:config, ExFloatingUI.Configuration, default: nil)
  attr(:triggers, :list, default: [])
  slot(:button, required: true)
  slot(:inner_block, required: true)

  defp panel(assigns) do
    ~H"""
    <div id={"#{@id}-root"} class={@root_class}>
      {render_slot(@button)}
      <ExFloatingUI.floating
        id={@id}
        class="hidden w-max rounded-md rounded-lg! bg-base-100 shadow-lg focus:outline-hidden"
        config={@config || ExFloatingUI.dropdown()}
        triggers={[
          %ExFloatingUI.Trigger{trigger: "##{@button_id}", events: [click: :toggle, focus: :show]}
          | @triggers
        ]}
        role="menu"
        aria-orientation="vertical"
        aria-labeledby={@button_id}
        tabindex="-1"
        target={@target || "##{@button_id}"}
      >
        <ul>
          {render_slot(@inner_block)}
        </ul>
      </ExFloatingUI.floating>
    </div>
    """
  end

  slot(:inner_block, required: true)

  defp error(assigns) do
    ~H"""
    <p class="mt-3 flex gap-3 text-sm/6 text-danger">
      <span class="hero-exclamation-circle-mini mt-0.5 size-5 flex-none" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  attr(:field, :atom, required: true, values: [:date_field, :end_date_field])
  attr(:selected, :map, required: true)
  attr(:hour_format, :atom, required: true)
  attr(:military_time?, :boolean, required: true)
  attr(:seconds?, :boolean, required: true)
  attr(:myself, :any)

  defp time_picker(assigns) do
    ~H"""
    <div class="grid grid-cols-[repeat(6,max-content)] grid-rows-[repeat(1,max-content)] items-center text-center text-xl">
      <input
        class="size-10 cursor-pointer border-none bg-transparent p-0 text-center text-xl font-extrabold caret-transparent placeholder:font-normal"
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
        class="size-10 cursor-pointer border-none bg-transparent p-0 text-center text-xl font-extrabold caret-transparent placeholder:font-normal"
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
      <span :if={@seconds?}>:</span>
      <input
        :if={@seconds?}
        class="size-10 cursor-pointer border-none bg-transparent p-0 text-center text-xl font-extrabold caret-transparent placeholder:font-normal"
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
            "cursor-pointer",
            (@selected.meridiem == :am && "font-extrabold opacity-100") || "opacity-50"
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
            "cursor-pointer",
            (@selected.meridiem == :pm && "font-extrabold opacity-100") || "opacity-50"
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
    <div class="flex justify-center gap-3 pb-1 text-xs">
      <button
        :for={{time, label} <- quick_times(@field)}
        type="button"
        class="cursor-pointer text-base-content/60 hover:text-link"
        phx-click="quick_time"
        phx-value-field={@field}
        phx-value-time={time}
        phx-target={@myself}
      >
        {label}
      </button>
    </div>
    """
  end

  # Seconds the picker hides can be neither seen nor edited, so a time edit zeroes them. An end keeps :59, which reads
  # as through the minute, as "End of day" sets it.
  @spec drop_hidden_seconds(partial_time(), :date_field | :end_date_field, boolean()) :: partial_time()
  defp drop_hidden_seconds(selected_time, _field, true = _seconds?), do: selected_time
  defp drop_hidden_seconds(%{second: 59} = selected_time, :end_date_field, false), do: selected_time
  defp drop_hidden_seconds(selected_time, _field, false), do: %{selected_time | second: 0}

  defp quick_times(:date_field), do: [{"start_of_day", gettext("Start of day")}, {"now", gettext("Current time")}]
  defp quick_times(:end_date_field), do: [{"now", gettext("Current time")}, {"end_of_day", gettext("End of day")}]

  @spec quick_time(String.t(), String.t(), boolean()) :: Time.t()
  defp quick_time("start_of_day", _timezone, _seconds?), do: ~T[00:00:00]
  defp quick_time("end_of_day", _timezone, _seconds?), do: ~T[23:59:59]

  defp quick_time("now", timezone, seconds?) do
    now = timezone |> DateTime.now!() |> DateTime.to_time() |> Time.truncate(:second)
    if seconds?, do: now, else: %{now | second: 0}
  end
end
