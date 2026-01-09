defmodule LiveDatePicker do
  @moduledoc """
  LiveDatePicker keeps the contexts that define your domain
  and business logic.

  Contexts are also responsible for managing your data, regardless
  if it comes from the database, an external API or others.
  """

  use Phoenix.Component
  use Gettext, backend: LiveDatePicker.Gettext

  alias Phoenix.HTML.FormField

  @doc """
  My doc comment
  """
  @doc section: :component
  @use_cldr? Enum.all?([Cldr, Cldr.Date, Cldr.DateTime], &(elem(Code.ensure_compiled(&1), 0) == :module))

  # Functional
  attr(:id, :string, required: true)
  attr(:type, :any, default: DateTime, values: ["date", "datetime", Date, DateTime])
  attr(:style, :atom, default: :tailwind, values: [:tailwind, :daisyui, :none])

  attr(:current_date, Date,
    doc: "Sets the date the calendar is viewing. The 'Today' button will jump back to this date as well."
  )

  attr(:date_field, FormField,
    required: true,
    doc: "The form field for a date/datetime or the start of a date/datetime range."
  )

  attr(:end_date_field, FormField,
    default: nil,
    doc: "The form field for the end of a date/datetime range."
  )

  if @use_cldr? do
    attr(:date_format, :string,
      default: "MM/dd/yyyy",
      doc: "A CLDR date format string. Only available if `:ex_cldr` is installed."
    )

    attr(:time_format, :string,
      default: "hh:mm:ss aa",
      doc: "A CLDR time format string. Only available if `:ex_cldr` is installed."
    )
  else
    attr(:hour_format, :atom, default: :h23, values: [:h11, :h12, :h23, :h24])
  end

  attr(:week_starts, :atom,
    default: :default,
    values: [:default, :sunday, :monday, :tuesday, :wednesday, :thursday, :friday, :saturday]
  )

  attr(:timezone, :string,
    default: "Etc/UTC",
    doc: """
    The timezone that the input is selecting in. Form values are submitted as the selected time shifted to UTC as an ISO-8601 string.
    """
  )

  # Formatting
  attr(:date_placeholder, :string, default: nil, doc: "The text input placeholder string for the date / start date.")

  attr(:end_date_placeholder, :string,
    default: nil,
    doc: "The text input placeholder string for the end date. Only applicable if an end date field has been supplied."
  )

  attr(:format_month_year, {:fun, 1},
    doc: """
    A 1-arity function which takes the current date as a Date and formats it to a
    string representing the month and year displayed by the picker.
    """
  )

  attr(:format_week_day, {:fun, 1},
    doc: """
    A 1-arity function which takes the current date as a Date and formats it to a
    string representing the day of week (e.g. sun, mon, ...) displayed by the picker.
    """
  )

  attr(:format_day, {:fun, 1},
    doc: """
    A 1-arity function which takes each Date within the view of the current month and
    formats it to a string representing the day of the cell displayed by the picker.
    """
  )

  attr(:format_input, {:fun, 1},
    doc: """
    A 1-arity function which takes a date or datetime and returns a string which will be displayed in the text inputs
    for the date and end date fields. If the input is a datetime, this function will be called with a time zone aware
    datetime in the time zone of the `:timezone` attribute.
    """
  )

  # Style
  @class_attrs LiveDatePicker.ClassUtils.class_attrs()
  for {_class_attr, spec} <- LiveDatePicker.ClassUtils.styles() do
    attr(spec.attr, :any, default: nil, doc: spec.doc)
  end

  attr(:selection_padding, :string, examples: ["p-2", "p-10"])

  def date_picker(%{date_field: %FormField{}, end_date_field: end_date_field} = assigns)
      when is_nil(end_date_field) or is_struct(end_date_field, FormField) do
    assigns =
      assigns
      |> update(:type, fn
        "date" -> Date
        "datetime" -> DateTime
        type when is_atom(type) -> type
      end)
      |> assert_field_type()
      |> assign(:class_attrs, for(class <- @class_attrs, do: {class, Map.fetch!(assigns, class)}))
      |> assign_new(:current_date, fn ->
        case assigns[:current_date] do
          nil -> Date.utc_today()
          %DateTime{} = current_date -> current_date |> DateTime.shift_zone!(assigns.timezone) |> DateTime.to_date()
          %Date{} = current_date -> current_date
        end
      end)
      |> assign_new(:format_month_year, fn -> &format_month_year/1 end)
      |> assign_new(:format_week_day, fn -> &format_week_day/1 end)
      |> assign_new(:format_day, fn -> &format_day/1 end)
      |> assign_input_format()
      |> assign_new(:selection_padding, fn -> "p-0.5" end)

    ~H"""
    <.live_component
      id={@id}
      module={LiveDatePicker.Component}
      type={@type}
      style={@style}
      current_date={@current_date}
      date_field={@date_field}
      end_date_field={@end_date_field}
      hour_format={@hour_format}
      week_starts={@week_starts}
      timezone={@timezone}
      date_placeholder={@date_placeholder}
      end_date_placeholder={@end_date_placeholder}
      format_month_year={@format_month_year}
      format_week_day={@format_week_day}
      format_day={@format_day}
      format_input={@format_input}
      selection_padding={@selection_padding}
      {@class_attrs}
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
          message: "Datepicker expected both date_field and end_date_field values to be a #{inspect(type)}.
            [date_field=#{inspect(date_field_struct)}, end_date_field=#{inspect(end_date_field_struct)}]"

      _ ->
        assigns
    end
  end

  defp assert_field_type(assigns), do: assigns

  if @use_cldr? do
    defp format_month_year(%Date{} = date), do: Cldr.Date.to_string!(date, format: "MMMM yy")
    defp format_week_day(%Date{} = date), do: Cldr.Date.to_string!(date, format: "E")
    defp format_day(%Date{} = date), do: Cldr.Date.to_string!(date, format: "dd")

    defp assign_input_format(assigns) do
      date_format = ensure_padded(assigns.date_format)
      time_format = ensure_padded(assigns.time_format)
      full_format_string = "#{date_format} #{time_format}"
      input_mask = get_input_mask!(full_format_string)
      format_parts = Regex.named_captures(input_mask, full_format_string)

      hour_format =
        case format_parts do
          %{"hour_11" => _} -> :h11
          %{"hour_12" => _} -> :h12
          %{"hour_23" => _} -> :h23
          %{"hour_24" => _} -> :h24
        end

      assigns
      |> assign(:hour_format, hour_format)
      |> assign_new(:format_input, fn ->
        fn
          %Date{} = date -> Cldr.Date.to_string!(date, format: date_format)
          %DateTime{} = datetime -> Cldr.DateTime.to_string!(datetime, format: full_format_string)
        end
      end)
    end

    @datetime_fields ~r/[MdyKkHhmsa]+/
    defp ensure_padded(datetime_format) do
      Regex.replace(@datetime_fields, datetime_format, fn
        "y" <> _rest = year -> if String.length(year) == 2, do: year, else: "yyyy"
        field -> if String.length(field) == 1, do: field <> field, else: field
      end)
    end

    defp get_input_mask!(datetime_format) do
      @datetime_fields
      |> Regex.replace(Regex.escape(datetime_format), fn
        "M" <> _ -> "(?<month>.+)"
        "d" <> _ -> "(?<day>.+)"
        "y" <> _ -> "(?<year>.+)"
        "K" <> _ -> "(?<hour_11).+)"
        "h" <> _ -> "(?<hour_12>.+)"
        "H" <> _ -> "(?<hour_23>.+)"
        "k" <> _ -> "(?<hour_24>.+)"
        "m" <> _ -> "(?<minute>.+)"
        "s" <> _ -> "(?<second>.+)"
        "a" <> _ -> "(?<meridiem>.+)"
      end)
      |> Regex.compile!("u")
    end
  else
    defp format_month_year(%Date{} = date), do: "#{months(date.month)} #{date.year}"
    defp format_week_day(%Date{} = date), do: date |> Date.day_of_week(:monday) |> monday_based_day_of_week()
    defp format_day(%Date{} = date), do: String.pad_leading("#{date.day}", 2, "0")

    defp assign_input_format(assigns) do
      assign_new(assigns, :format_input, fn ->
        fn
          %Date{} = date -> Date.to_iso8601(date)
          %DateTime{} = datetime -> DateTime.to_iso8601(datetime)
        end
      end)
    end

    defp months(1), do: gettext("January")
    defp months(2), do: gettext("February")
    defp months(3), do: gettext("March")
    defp months(4), do: gettext("April")
    defp months(5), do: gettext("May")
    defp months(6), do: gettext("June")
    defp months(7), do: gettext("July")
    defp months(8), do: gettext("August")
    defp months(9), do: gettext("September")
    defp months(10), do: gettext("October")
    defp months(11), do: gettext("November")
    defp months(12), do: gettext("December")

    defp monday_based_day_of_week(1), do: gettext("Mon")
    defp monday_based_day_of_week(2), do: gettext("Tue")
    defp monday_based_day_of_week(3), do: gettext("Wed")
    defp monday_based_day_of_week(4), do: gettext("Thu")
    defp monday_based_day_of_week(5), do: gettext("Fri")
    defp monday_based_day_of_week(6), do: gettext("Sat")
    defp monday_based_day_of_week(7), do: gettext("Sun")
  end
end
