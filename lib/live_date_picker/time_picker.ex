defmodule LiveDatePicker.TimePicker do
  @moduledoc false
  # The time panel under the calendar, with its quick times.
  use Phoenix.Component
  use Gettext, backend: LiveDatePicker.Gettext

  import LiveDatePicker.Clock

  @type partial_time :: %{
          hour: integer() | nil,
          minute: integer() | nil,
          second: integer() | nil,
          meridiem: :am | :pm | nil
        }

  attr(:field, :atom, required: true, values: [:date_field, :end_date_field])
  attr(:selected, :map, required: true)
  attr(:hour_format, :atom, required: true)
  attr(:military_time?, :boolean, required: true)
  attr(:seconds?, :boolean, required: true)
  attr(:myself, :any)

  def time_picker(assigns) do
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
  def drop_hidden_seconds(selected_time, _field, true = _seconds?), do: selected_time
  def drop_hidden_seconds(%{second: 59} = selected_time, :end_date_field, false), do: selected_time
  def drop_hidden_seconds(selected_time, _field, false), do: %{selected_time | second: 0}

  defp quick_times(:date_field), do: [{"start_of_day", gettext("Start of day")}, {"now", gettext("Current time")}]
  defp quick_times(:end_date_field), do: [{"now", gettext("Current time")}, {"end_of_day", gettext("End of day")}]

  @spec quick_time(String.t(), String.t(), boolean()) :: Time.t()
  def quick_time("start_of_day", _timezone, _seconds?), do: ~T[00:00:00]
  def quick_time("end_of_day", _timezone, _seconds?), do: ~T[23:59:59]

  def quick_time("now", timezone, seconds?) do
    now = timezone |> DateTime.now!() |> DateTime.to_time() |> Time.truncate(:second)
    if seconds?, do: now, else: %{now | second: 0}
  end
end
