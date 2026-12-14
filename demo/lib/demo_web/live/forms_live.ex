defmodule DemoWeb.FormsLive do
  @moduledoc """
  The Forms page: how the picker's values reach the form around it, and how the form's errors reach the picker.
  """
  use DemoWeb, :live_view

  @submit %{id: :sub_start, end: :sub_end, type: DateTime}
  @preset %{id: :preset_start, end: :preset_end, type: DateTime}
  @required %{id: :req_start, end: :req_end, type: Date, required: true}
  @checked %{id: :week_start, end: :week_end, type: Date}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Forms",
       submit: @submit,
       preset: @preset,
       required: @required,
       checked: @checked,
       submitted: %{},
       preset_values: %{},
       required_submitted: %{},
       checked_values: %{},
       checked_errors: []
     )}
  end

  @impl true
  def handle_event("submit", %{"sub" => params}, socket) do
    {:noreply, assign(socket, :submitted, cast(%{}, params, [@submit]))}
  end

  def handle_event("preset_change", %{"preset" => params}, socket) do
    {:noreply, update(socket, :preset_values, &cast(&1, params, [@preset]))}
  end

  def handle_event("preset", %{"range" => range}, socket) do
    now = DateTime.truncate(DateTime.utc_now(), :second)

    values =
      case range do
        "day" -> %{"preset_start" => DateTime.shift(now, day: -1), "preset_end" => now}
        "week" -> %{"preset_start" => DateTime.shift(now, week: -1), "preset_end" => now}
        "clear" -> %{"preset_start" => nil, "preset_end" => nil}
      end

    {:noreply, assign(socket, :preset_values, values)}
  end

  def handle_event("required_submit", %{"req" => params}, socket) do
    {:noreply, assign(socket, :required_submitted, cast(%{}, params, [@required]))}
  end

  def handle_event("checked_change", %{"week" => params}, socket) do
    values = cast(socket.assigns.checked_values, params, [@checked])

    errors =
      case {values["week_start"], values["week_end"]} do
        {%Date{} = start, %Date{} = finish} ->
          if Date.diff(finish, start) > 6, do: [week_end: {"must be within a week of the start", []}], else: []

        _open ->
          []
      end

    {:noreply, assign(socket, checked_values: values, checked_errors: errors)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current={:forms}>
      <.page_header title="Forms">
        The picker's values are ordinary inputs of the form around it, so the usual
        <code>phx-change</code>
        and <code>phx-submit</code>
        handlers receive them as ISO 8601 strings, and the form's errors show on the picker.
      </.page_header>

      <div class="grid grid-cols-1 gap-5 xl:grid-cols-2">
        <.form :let={form} for={to_form(@submitted, as: :sub)} id="submit-form" phx-submit="submit">
          <.example
            title="Submit only"
            note="The form has no phx-change, so it only hears the picker when it is submitted."
            code={snippet(@submit)}
          >
            <LiveDatePicker.date_picker
              id="sub_start"
              type={DateTime}
              date_field={form[:sub_start]}
              end_date_field={form[:sub_end]}
            />
            <button type="submit" class="btn mt-1 btn-sm btn-primary">Submit</button>
            <:value label="submitted start">{show_value(@submitted["sub_start"])}</:value>
            <:value label="submitted end">{show_value(@submitted["sub_end"])}</:value>
          </.example>
        </.form>

        <.form
          :let={form}
          for={to_form(@preset_values, as: :preset)}
          id="preset-form"
          phx-change="preset_change"
        >
          <.example
            title="Set by the server"
            note="The buttons set the range on the server. A new value also replaces any invalid text in the inputs."
            code={snippet(@preset)}
          >
            <LiveDatePicker.date_picker
              id="preset_start"
              type={DateTime}
              date_field={form[:preset_start]}
              end_date_field={form[:preset_end]}
            />
            <div class="mt-1 flex gap-2">
              <button type="button" class="btn btn-sm" phx-click="preset" phx-value-range="day">
                Last 24 hours
              </button>
              <button type="button" class="btn btn-sm" phx-click="preset" phx-value-range="week">
                Last 7 days
              </button>
              <button
                type="button"
                class="btn btn-ghost btn-sm"
                phx-click="preset"
                phx-value-range="clear"
              >
                Clear
              </button>
            </div>
            <:value label="start">{show_value(@preset_values["preset_start"])}</:value>
            <:value label="end">{show_value(@preset_values["preset_end"])}</:value>
          </.example>
        </.form>

        <.form
          :let={form}
          for={to_form(@required_submitted, as: :req)}
          id="required-form"
          phx-submit="required_submit"
        >
          <.example
            title="Required"
            note="required marks both inputs, so the browser asks for them before the form submits."
            code={snippet(@required)}
          >
            <LiveDatePicker.date_picker
              id="req_start"
              type={Date}
              date_field={form[:req_start]}
              end_date_field={form[:req_end]}
              required
            />
            <button type="submit" class="btn mt-1 btn-sm btn-primary">Submit</button>
            <:value label="submitted start">{show_value(@required_submitted["req_start"])}</:value>
            <:value label="submitted end">{show_value(@required_submitted["req_end"])}</:value>
          </.example>
        </.form>

        <.form
          :let={form}
          for={to_form(@checked_values, as: :week, errors: @checked_errors)}
          id="checked-form"
          phx-change="checked_change"
        >
          <.example
            title="Errors from the server"
            errors
            note="The server allows at most a week. Pick a longer range and its error shows under the picker."
            code={snippet(@checked)}
          >
            <LiveDatePicker.date_picker
              id="week_start"
              type={Date}
              date_field={form[:week_start]}
              end_date_field={form[:week_end]}
            />
            <:value label="start">{show_value(@checked_values["week_start"])}</:value>
            <:value label="end">{show_value(@checked_values["week_end"])}</:value>
          </.example>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
