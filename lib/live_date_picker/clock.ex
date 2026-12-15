defmodule LiveDatePicker.Clock do
  @moduledoc false
  # Hour numberings, and conversion between them and an Elixir `Time` hour.
  #
  # CLDR symbol=kk; format=:h24; range=starts at 24 - ends at 23 (1 - 24)
  # CLDR symbol=HH; format=:h23; range=starts at 00 - ends at 23 (0 - 23)
  # CLDR symbol=KK; format=:h11; range=am/pm start at 00 - ends at 11 (0 - 11)
  # CLDR symbol=hh; format=:h12; range=am/pm start at 12 - ends at 11 (1 - 12)

  @type hour_format :: :h11 | :h12 | :h23 | :h24

  # Converts an Elixir DateTime hour (which starts at 0 and ends at 23) to the supplied hour format.
  @spec shift_to_hour_format(hour :: non_neg_integer(), format :: hour_format()) :: {non_neg_integer(), :am | :pm | nil}
  def shift_to_hour_format(hour, :h12) when hour in [0, 12], do: {12, (hour == 0 && :am) || :pm}
  def shift_to_hour_format(hour, hour_format) when hour_format in [:h11, :h12] and hour < 12, do: {hour, :am}
  def shift_to_hour_format(hour, hour_format) when hour_format in [:h11, :h12], do: {hour - 12, :pm}
  def shift_to_hour_format(0, :h24), do: {24, nil}
  def shift_to_hour_format(hour, hour_format) when hour_format in [:h23, :h24], do: {hour, nil}

  # Converts an hour formatted hour back to a valid Elixir Time hour.
  @spec shift_from_hour_format(hour :: non_neg_integer(), format :: hour_format(), :am | :pm | nil) :: non_neg_integer()
  def shift_from_hour_format(24, :h24, _meridiem), do: 0
  def shift_from_hour_format(12, :h12, :am), do: 0
  def shift_from_hour_format(12, :h12, :pm), do: 12
  def shift_from_hour_format(hour, hour_format, :pm) when hour_format in [:h11, :h12], do: hour + 12
  def shift_from_hour_format(hour, _hour_format, _meridiem), do: hour

  @spec hour_format_min(hour_format()) :: 0 | 1
  def hour_format_min(hour_format) when hour_format in [:h24, :h12], do: 1
  def hour_format_min(hour_format) when hour_format in [:h23, :h11], do: 0

  @spec hour_format_max(hour_format()) :: 11 | 12 | 23 | 24
  def hour_format_max(:h11), do: 11
  def hour_format_max(:h12), do: 12
  def hour_format_max(:h24), do: 24
  def hour_format_max(:h23), do: 23

  # A typed hour in the clock's other numbering, as people type midnight on a 12-hour clock as "00 AM", and an afternoon
  # hour on a 24-hour clock, which is PM whatever was typed beside it, as the client mask reads it.
  @spec same_clock_hour(non_neg_integer(), :am | :pm | nil, hour_format()) :: {non_neg_integer(), :am | :pm | nil}
  def same_clock_hour(0, meridiem, :h12), do: {12, meridiem}
  def same_clock_hour(12, meridiem, :h11), do: {0, meridiem}
  def same_clock_hour(0, meridiem, :h24), do: {24, meridiem}
  def same_clock_hour(hour, _meridiem, format) when format in [:h11, :h12] and hour in 13..23, do: {hour - 12, :pm}
  def same_clock_hour(hour, meridiem, _hour_format), do: {hour, meridiem}
end
