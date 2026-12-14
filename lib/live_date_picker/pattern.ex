defmodule LiveDatePicker.Pattern do
  @moduledoc """
  Reads a CLDR date/time pattern, like `"MMM d, y h:mm aa"`, into parts so the date picker can mask and parse what
  a user types in that same pattern.

  A part is a run of one pattern letter, such as `{:month, "MMM"}`, or literal text, such as `{:literal, ", "}`.
  Year, month, day, hour, minute, second and AM/PM are typed. Every other pattern letter (weekday, era, timezone,
  quarter, ...) is a `:display` part: shown, but dropped by `editable/1`, so a user types `"MMM d, y HH:mm"` for a field
  displayed as `"EEEE, MMM d, y HH:mm zzzz"`.
  """

  @type field :: :year | :month | :day | :hour | :minute | :second | :meridiem | :display
  @type part :: {:literal, String.t()} | {field(), String.t()}

  @type names :: %{optional(:months) => %{pos_integer() => [String.t()]}, optional(:meridiems) => [String.t()]}

  @name_regex "\\p{L}[\\p{L}\\p{M}.]*(?:\\s++[\\p{L}\\p{M}.]+)*"

  @typed_fields %{
    "y" => :year,
    "M" => :month,
    "L" => :month,
    "d" => :day,
    "h" => :hour,
    "H" => :hour,
    "K" => :hour,
    "k" => :hour,
    "m" => :minute,
    "s" => :second,
    "a" => :meridiem
  }

  @doc """
  Splits a CLDR pattern into its parts.
  """
  @spec parts(String.t()) :: [part()]
  def parts(pattern), do: pattern |> String.graphemes() |> tokenize([])

  defp tokenize([], parts), do: Enum.reverse(parts)
  defp tokenize(["'", "'" | rest], parts), do: tokenize(rest, add_literal(parts, "'"))

  defp tokenize(["'" | rest], parts) do
    {quoted, rest} = read_quoted(rest, "")
    tokenize(rest, add_literal(parts, quoted))
  end

  defp tokenize([char | rest] = graphemes, parts) do
    if char =~ ~r/^[A-Za-z]$/ do
      {run, rest} = Enum.split_while(graphemes, &(&1 == char))
      tokenize(rest, [{Map.get(@typed_fields, char, :display), Enum.join(run)} | parts])
    else
      tokenize(rest, add_literal(parts, char))
    end
  end

  defp read_quoted([], quoted), do: {quoted, []}
  defp read_quoted(["'", "'" | rest], quoted), do: read_quoted(rest, quoted <> "'")
  defp read_quoted(["'" | rest], quoted), do: {quoted, rest}
  defp read_quoted([char | rest], quoted), do: read_quoted(rest, quoted <> char)

  defp add_literal([{:literal, text} | parts], more), do: [{:literal, text <> more} | parts]
  defp add_literal(parts, text), do: [{:literal, text} | parts]

  @doc """
  Drops the `:display` parts a user never types, with the literal text that separates each from the rest. A 12-hour
  hour with no AM/PM left to type (`"h:mm"`, or `"h:mm B"` once `B` is dropped) gets an `"a"` after the last time field,
  so a typed time is never ambiguous.
  """
  @spec editable([part()]) :: [part()]
  def editable(parts), do: parts |> drop_auto([]) |> add_meridiem()

  defp add_meridiem(parts) do
    twelve_hour? = Enum.any?(parts, &match?({:hour, <<letter, _rest::binary>>} when letter in ~c"hK", &1))

    if twelve_hour? and not List.keymember?(parts, :meridiem, 0) do
      after_last_time_field =
        length(parts) - Enum.find_index(Enum.reverse(parts), &(elem(&1, 0) in [:hour, :minute, :second]))

      {time, rest} = Enum.split(parts, after_last_time_field)
      time ++ [{:literal, " "}, {:meridiem, "a"}] ++ rest
    else
      parts
    end
  end

  defp drop_auto([{:display, _run}, {:literal, _text} | rest], acc), do: drop_auto(rest, acc)
  defp drop_auto([{:display, _run} | rest], [{:literal, _text} | acc]), do: drop_auto(rest, acc)
  defp drop_auto([{:display, _run} | rest], acc), do: drop_auto(rest, acc)
  defp drop_auto([part | rest], acc), do: drop_auto(rest, [part | acc])
  defp drop_auto([], acc), do: Enum.reverse(acc)

  @doc """
  Whether typing in these parts can give a whole date: they hold a year, a month and a day.
  """
  @spec typeable?([part()]) :: boolean()
  def typeable?(parts), do: Enum.all?([:year, :month, :day], &List.keymember?(parts, &1, 0))

  @doc """
  Writes parts back as a CLDR pattern, quoting literal text that holds letters.
  """
  @spec to_pattern([part()]) :: String.t()
  def to_pattern(parts) do
    Enum.map_join(parts, fn
      {:literal, text} -> if text =~ ~r/[A-Za-z']/, do: "'" <> String.replace(text, "'", "''") <> "'", else: text
      {_field, run} -> run
    end)
  end

  @doc """
  Writes parts as a hint of what to type, like `"MM/DD/YYYY hh:mm AM/PM"`.

  ## Arguments

    * `label` - a 2-arity function given each field and its pattern run, returning the field's label.
  """
  @spec hint([part()], (field(), String.t() -> String.t())) :: String.t()
  def hint(parts, label) do
    Enum.map_join(parts, fn
      {:literal, text} -> text
      {field, run} -> label.(field, run)
    end)
  end

  @doc """
  Describes each part for the client side input mask, as JSON-ready maps. Each field carries its `hint/2` label, so
  the mask can preview the parts not typed yet.

  ## Arguments

    * `names` - the month names (keyed by pattern length, 3 or 4) and AM/PM names in the user's locale.
    * `label` - the same label function given to `hint/2`.
    * `today` - the date a short year is read near, as `parse/4` takes it.
  """
  @spec mask_spec([part()], names(), (field(), String.t() -> String.t()), Date.t()) :: [map()]
  def mask_spec(parts, names, label, today) do
    Enum.map(parts, fn
      {:literal, text} ->
        %{t: "lit", v: text}

      {field, run} ->
        field |> field_spec(run, names) |> Map.replace(:century, today.year) |> Map.put(:label, label.(field, run))
    end)
  end

  defp field_spec(:month, run, names) when byte_size(run) >= 3,
    do: %{t: "name", options: month_names(names, run), number: true}

  defp field_spec(:meridiem, _run, names), do: %{t: "name", options: names.meridiems, number: false, meridiem: true}

  # A four digit year cut short at a separator is filled out to a year near `century`, this year.
  defp field_spec(:year, run, _names) when run != "yy", do: %{t: "num", len: 4, pad: false, max: 9999, century: true}

  # An hour past the field's last clamps to it, except that a 12-hour field (`pm`) reads 13 to 23 as afternoon hours.
  defp field_spec(:hour, run, _names) do
    spec = %{t: "num", len: 2, pad: byte_size(run) >= 2, max: max_value(:hour, run), clamp: true}
    if String.starts_with?(run, ["h", "K"]), do: Map.put(spec, :pm, true), else: spec
  end

  defp field_spec(field, run, _names),
    do: %{t: "num", len: digits(field, run), pad: byte_size(run) >= 2, max: max_value(field, run)}

  @doc """
  Parses text typed in the pattern of `parts` into its field values. A year typed with one or two digits, in a two or
  four digit year field, lands within 80 years before and 20 years after `today`. Returns `:error` when the text does
  not fit the pattern.

  ## Arguments

    * `names` - the same names given to `mask_spec/2`.
  """
  @spec parse(String.t(), [part()], names(), Date.t()) :: {:ok, %{atom() => integer() | :am | :pm}} | :error
  def parse(text, parts, names, today) do
    fields = Enum.reject(parts, &match?({:literal, _text}, &1))

    case Regex.run(parse_regex(parts), String.trim(text)) do
      [_whole | captures] ->
        fields |> Enum.zip(captures) |> Enum.reduce_while({:ok, %{}}, &put_field(&1, &2, names, today))

      _no_match ->
        :error
    end
  end

  defp put_field({part, capture}, {:ok, values}, names, today) do
    case field_value(part, capture, names, today) do
      {:ok, value} -> {:cont, {:ok, Map.put(values, elem(part, 0), value)}}
      :error -> {:halt, :error}
    end
  end

  @doc ~S"""
  The regex `parse/4` matches typed text against, with a capture group per field in pattern order, so `parse/4` can
  zip the captures with the non-literal parts. For `"MMM d, y"` it is

      ^(\p{L}[\p{L}\p{M}.]*(?:\s++[\p{L}\p{M}.]+)*|\d{1,2})\s*(\d{1,2})\s*,\s*(\d{1,4})$

  which accepts `"Dec 8, 2026"`, `"dec 8,2026"` and `"12 8 , 2026"` alike. Each part becomes:

    * a literal - itself, trimmed and escaped (so `"."` matches only a dot), with optional whitespace (`\s*`) on both
      sides and no capture group. A separator that is only a space becomes a single `\s*`, so the space is optional
      too; two `\s*` in a row would try every split of a long run of spaces before failing.
    * a month name field (`MMM` or longer) - a name or one or two digits. A name is a letter in any script, then
      letters, combining marks (such as Thai vowel signs) or dots, and more such words after whitespace, as in the
      Spanish `"p. m."`. The whitespace inside a name is possessive (`\s++`): it takes the whole run or none of it, so
      a long run of spaces is not split between the name and the separator after it. Starting with a letter keeps a
      `"."` separator from being read as a name, while abbreviations like `"déc."` keep their dot. Which name it
      spells is decided after matching.
    * AM/PM - the same name shape, without the digits.
    * any other field - one digit up to as many as the field holds (`\d{1,4}` for a four digit year, `\d{1,2}`
      otherwise), so `"8"` stands for `"08"` and a short year can be read as a year near today.

  The regex is anchored (`^...$`) to the whole text, ignores case (`"pm"` for `"PM"`) and reads the text as Unicode,
  which the `\p{...}` classes need.
  """
  @spec parse_regex([part()]) :: Regex.t()
  def parse_regex(parts) do
    parts
    |> Enum.map_join(fn
      {:literal, text} ->
        case String.trim(text) do
          "" -> "\\s*"
          trimmed -> "\\s*" <> Regex.escape(trimmed) <> "\\s*"
        end

      {:month, run} when byte_size(run) >= 3 ->
        "(#{@name_regex}|\\d{1,2})"

      {:meridiem, _run} ->
        "(#{@name_regex})"

      {field, run} ->
        "(\\d{1,#{digits(field, run)}})"
    end)
    |> then(&Regex.compile!("^" <> &1 <> "$", "iu"))
  end

  defp field_value({:month, run}, capture, names, _today) when byte_size(run) >= 3 do
    case Integer.parse(capture) do
      {month, ""} -> {:ok, month}
      _name -> with {:ok, index} <- match_name(month_names(names, run), capture), do: {:ok, index + 1}
    end
  end

  defp field_value({:meridiem, _run}, capture, names, _today) do
    with {:ok, index} <- match_name(names.meridiems, capture), do: {:ok, Enum.at([:am, :pm], index)}
  end

  # A year of one or two digits, in any year field, is read as a year near today.
  defp field_value({:year, _run}, capture, _names, today) when byte_size(capture) <= 2 do
    year = div(today.year, 100) * 100 + String.to_integer(capture)
    {:ok, if(year > today.year + 20, do: year - 100, else: year)}
  end

  defp field_value(_part, capture, _names, _today), do: {:ok, String.to_integer(capture)}

  # Finds the name `typed` spells, ignoring case and accents: an exact match, the only name it begins, or the only
  # abbreviation it spells out ("decembre" for "déc."). The client mask's `matchName` follows the same steps.
  defp match_name(options, typed) do
    typed = normalize(typed)
    names = Enum.map(options, &normalize/1)

    with nil <- Enum.find_index(names, &(&1 == typed)),
         :error <- only_name(names, &String.starts_with?(&1, typed)),
         :error <- only_name(names, &String.starts_with?(typed, &1)) do
      :error
    else
      {:ok, index} -> {:ok, index}
      index when is_integer(index) -> {:ok, index}
    end
  end

  defp only_name(names, matches?) do
    case names |> Enum.with_index() |> Enum.filter(fn {name, _index} -> matches?.(name) end) do
      [{_name, index}] -> {:ok, index}
      _none_or_many -> :error
    end
  end

  # Spaces and dots are dropped too, so "pm", "p.m." and the "p. m." written with a narrow no-break space all match.
  defp normalize(text), do: text |> String.normalize(:nfd) |> String.replace(~r/[\p{M}\s.]/u, "") |> String.downcase()

  defp month_names(names, run), do: Map.fetch!(names.months, min(byte_size(run), 4))

  defp digits(:year, "yy"), do: 2
  defp digits(:year, _run), do: 4
  defp digits(_field, _run), do: 2

  defp max_value(:year, _run), do: 9999
  defp max_value(:month, _run), do: 12
  defp max_value(:day, _run), do: 31
  defp max_value(:hour, "h" <> _), do: 12
  defp max_value(:hour, "H" <> _), do: 23
  defp max_value(:hour, "K" <> _), do: 11
  defp max_value(:hour, "k" <> _), do: 24
  defp max_value(field, _run) when field in [:minute, :second], do: 59
end
