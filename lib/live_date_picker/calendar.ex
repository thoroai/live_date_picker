defmodule LiveDatePicker.Calendar do
  @moduledoc false
  # The day grid: the weeks a month shows, the classes marking the selection and its hover preview, and the month and
  # year panel.

  @week_starts :sunday

  # The weeks shown for the month of `date`, from the first day of its first week to the last day of its last.
  @spec grid(Date.t()) :: %{
          current_date: Date.t(),
          month_start: Date.t(),
          month_end: Date.t(),
          calendar_start: Date.t(),
          calendar_end: Date.t(),
          days: [Date.t()]
        }
  def grid(%Date{} = date) do
    month_start = Date.beginning_of_month(date)
    month_end = Date.end_of_month(date)
    calendar_start = Date.beginning_of_week(month_start, @week_starts)
    calendar_end = Date.end_of_week(month_end, @week_starts)

    %{
      current_date: date,
      month_start: month_start,
      month_end: month_end,
      calendar_start: calendar_start,
      calendar_end: calendar_end,
      days: calendar_start |> Date.range(calendar_end) |> Enum.map(& &1)
    }
  end

  # Whether no day of the month can be picked within the limits.
  @spec month_out_of_range?(integer(), 1..12, Date.t() | nil, Date.t() | nil) :: boolean()
  def month_out_of_range?(year, month, min_date, max_date) do
    month_start = Date.new!(year, month, 1)

    (not is_nil(min_date) and Date.before?(Date.end_of_month(month_start), min_date)) or
      (not is_nil(max_date) and Date.after?(month_start, max_date))
  end

  @spec month_name(1..12) :: String.t()
  def month_name(month), do: Localize.Date.to_string!(Date.new!(2000, month, 1), format: "MMMM")

  # The years the month and year panel offers: the limits' years, or 50 years back and 10 ahead of today.
  @spec year_options(Date.t() | nil, Date.t() | nil, Date.t()) :: Range.t()
  def year_options(min_date, max_date, today) do
    first_year = if min_date, do: min_date.year, else: today.year - 50
    last_year = if max_date, do: max_date.year, else: today.year + 10
    first_year..last_year//1
  end

  @spec out_of_range?(Date.t(), Date.t() | nil, Date.t() | nil) :: boolean()
  def out_of_range?(day, min_date, max_date) do
    (not is_nil(min_date) and Date.before?(day, min_date)) or (not is_nil(max_date) and Date.after?(day, max_date))
  end

  # The classes marking a day cell's part in the selection. A lone bound, with the other open or not picked yet, is
  # both the first and last day of its own one-day selection.
  @spec selection_classes(Date.t(), Date.t() | nil, Date.t() | nil) :: [String.t() | false]
  def selection_classes(day, %Date{} = start_date, %Date{} = end_date) do
    [
      day == start_date && "first-date",
      day == end_date && "last-date",
      day in Date.range(start_date, end_date) && "date-in-range"
    ]
  end

  def selection_classes(day, start_date, end_date) do
    if day == (start_date || end_date), do: ["first-date", "last-date", "date-in-range"], else: []
  end

  # The fixed bound a hovered day previews a range against: the bound not being edited, in a range picker.
  @spec preview_anchor(Phoenix.HTML.FormField.t() | nil, :start | :end | nil, Date.t() | nil, Date.t() | nil) ::
          Date.t() | nil
  def preview_anchor(nil, _editing, _start_date, _end_date), do: nil
  def preview_anchor(_end_date_field, nil, _start_date, _end_date), do: nil
  def preview_anchor(_end_date_field, :start, _start_date, end_date), do: end_date
  def preview_anchor(_end_date_field, :end, start_date, _end_date), do: start_date

  # Which side of the shown weeks the anchor lies on when it is not shown, so a preview can run off that edge.
  @spec anchor_offscreen(Date.t() | nil, Date.t(), Date.t()) :: String.t() | nil
  def anchor_offscreen(nil, _calendar_start, _calendar_end), do: nil

  def anchor_offscreen(anchor, calendar_start, calendar_end) do
    cond do
      Date.before?(anchor, calendar_start) -> "before"
      Date.after?(anchor, calendar_end) -> "after"
      true -> nil
    end
  end
end
