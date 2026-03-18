defmodule LiveDatePicker.ClassUtils do
  @moduledoc false
  @styles %{
    container: %{
      attr: :container_class,
      doc: "",
      base: "pb-2",
      daisyui: "text-base-content"
    },
    inputs_container: %{
      attr: :inputs_container_class,
      doc: "",
      required: "group/inputs",
      base: "flex items-center w-fit rounded-sm"
    },
    date_input: %{
      attr: :date_input_class,
      doc: "",
      base: "rounded-r-none",
      daisyui: "input"
    },
    date_to: %{
      attr: :date_to_class,
      doc: "",
      base: "inline-flex items-center p-2 border-x-0 rounded-none",
      daisyui: "input w-fit text-base-content/30"
    },
    end_date_input: %{
      attr: :end_date_input_class,
      doc: "",
      base: "rounded-none",
      daisyui: "input"
    },
    calendar_button_container: %{
      attr: :calendar_button_container_class,
      doc: "",
      base: "rounded-l-none",
      daisyui: "input w-fit p-0"
    },
    calendar_button: %{
      attr: :calendar_button_class,
      doc: "",
      base: "inline-flex justify-center text-center items-center size-full px-1.5 focus:outline-none focus:ring-0"
    },
    outer_picker_container: %{
      attr: :outer_picker_container_class,
      doc: "",
      base: "select-none cursor-default rounded-lg border",
      daisyui: "bg-base-200 border-base-content/20"
    },
    inner_picker_container: %{
      attr: :inner_picker_container_class,
      doc: "",
      base: ""
    },
    calendar_container: %{
      attr: :calendar_container_class,
      doc: "",
      base: "",
      daisyui: ""
    },
    calendar: %{
      attr: :calendar_class,
      doc: "",
      base: "p-2 gap-1"
    },
    month_year: %{
      attr: :month_year_class,
      doc: "",
      base: ""
    },
    week_day: %{
      attr: :week_day_class,
      doc: "",
      base: "text-sm font-bold"
    },
    cells_container: %{
      attr: :cells_container_class,
      doc: "",
      base: "border rounded-lg",
      daisyui: "bg-base-100 border-base-content/20"
    },
    cell_grid: %{
      attr: :cell_grid_class,
      doc: "",
      base: "[&>*:not(:nth-last-child(-n+7))]:border-b [&>*:not(:nth-child(7n))]:border-r",
      tailwind: [
        "[&>*:not(:nth-last-child(-n+7))]:border-b-gray-200 [&>*:not(:nth-last-child(-n+7))]:dark:border-gray-700",
        "[&>*:not(:nth-child(7n))]:border-r-gray-200 [&>*:not(:nth-child(7n))]:dark:border-r-gray-700"
      ],
      daisyui: [
        "[&>*:not(:nth-last-child(-n+7))]:border-b-accent/20",
        "[&>*:not(:nth-child(7n))]:border-r-accent/20"
      ]
    },
    cell: %{
      attr: :cell_class,
      doc: "",
      base: "text-sm active:opacity-50 size-10"
    },
    selected_cell: %{
      attr: :selected_cell_class,
      doc: "",
      base: [
        "top-1/6 bottom-1/6 right-0 left-0",
        "group-[.first-date]:rounded-l-full group-[.first-date]:left-1/6",
        "group-[.last-date]:rounded-r-full group-[.last-date]:right-1/6"
      ],
      tailwind: "group-[.date-in-range]:bg-blue-500",
      daisyui: "group-[.date-in-range]:bg-blue-500"
    },
    cell_number_pos: %{
      attr: :cell_number_pos_class,
      doc: "",
      base: "top-1/2 left-1/2 transform -translate-x-1/2 -translate-y-1/2"
    },
    actions_container: %{
      attr: :actions_container_class,
      doc: "",
      base: "px-3 grid grid-flow-col-dense grid-cols-[1fr_1fr_min-content] grid-rows-1 gap-1"
    },
    action_today: %{
      attr: :action_today_class,
      doc: "",
      base: "",
      daisyui: "btn btn-primary"
    },
    action_clear: %{
      attr: :action_clear_class,
      doc: "",
      base: "",
      daisyui: "btn btn-outline"
    },
    action_hide_time: %{
      attr: :action_hide_time_class,
      doc: "",
      base: "",
      daisyui: "btn btn-square btn-outline"
    },
    time_picker_container: %{
      attr: :time_picker_container_class,
      doc: "",
      base: "flex flex-col justify-center items-center pr-2.5 border-l",
      daisyui: "border-l-base-content/20"
    },
    time_to: %{
      attr: :time_to_class,
      doc: "",
      base: "opacity-50"
    },
    time: %{
      attr: :time_class,
      doc: "",
      base: "p-0 size-10 text-center placeholder:font-normal font-extrabold text-xl cursor-pointer rounded-sm",
      daisyui: "focus:ring-2 focus:ring-base-content"
    }
  }

  def styles, do: @styles

  def class_attrs, do: for({_class_attr, spec} <- @styles, do: spec.attr)

  @type class_map :: %{optional(:base) => any(), optional(:default) => any(), optional(:extend) => any()}
  @spec class(atom(), :daisyui | :tailwind, class_map(), any()) :: any()
  def class(attributes, style, extend, context \\ nil)

  def class(attribute, style, extend, context) when is_binary(extend),
    do: class(attribute, style, %{extend: extend}, context)

  def class(attribute, style, extend, context) do
    spec = @styles |> Map.fetch!(attribute) |> spec_with_context(attribute, context)
    extend = extend_with_context(extend, context)

    [spec[:required], extend[:base] || spec.base, extend[:default] || spec[style], extend[:extend]]
  end

  defp extend_with_context(class_fn, _context) when is_function(class_fn, 0), do: class_fn.()
  defp extend_with_context(class_fn, context) when is_function(class_fn, 1), do: class_fn.(context)
  defp extend_with_context(class, _context), do: class

  defp spec_with_context(spec, :cell, context) do
    if Date.before?(context.day, context.month_start) || Date.after?(context.day, context.month_end) do
      daisy_classes = "bg-accent/10 text-base-content/50"
      Map.update(spec, :daisyui, daisy_classes, &"#{&1} #{daisy_classes}")
    else
      spec
    end
  end

  defp spec_with_context(spec, _attr, _context), do: spec
end
