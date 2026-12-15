defmodule LiveDatePicker.PatternTest do
  use ExUnit.Case, async: true

  alias LiveDatePicker.Pattern

  @names %{
    months: %{
      3 => ~w(janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc.),
      4 => ~w(janvier février mars avril mai juin juillet août septembre octobre novembre décembre)
    },
    meridiems: ["AM", "PM"]
  }

  @today ~D[2026-12-01]

  defp editable(pattern), do: pattern |> Pattern.parts() |> Pattern.editable()

  describe "parts/1" do
    test "splits fields from literals, reading quoted words as literals" do
      assert Pattern.parts("d 'de' MMMM 'de' y") == [
               {:day, "d"},
               {:literal, " de "},
               {:month, "MMMM"},
               {:literal, " de "},
               {:year, "y"}
             ]
    end

    test "reads a doubled quote as an apostrophe" do
      assert Pattern.parts("h 'o''clock'") == [{:hour, "h"}, {:literal, " o'clock"}]
    end

    test "reads a letter the picker cannot type, like a timezone, as a display part" do
      assert Pattern.parts("HH:mm zzzz") == [
               {:hour, "HH"},
               {:literal, ":"},
               {:minute, "mm"},
               {:literal, " "},
               {:display, "zzzz"}
             ]
    end
  end

  describe "editable/1" do
    test "drops a leading weekday with its separator" do
      assert "EEEE, MMMM d, y" |> editable() |> Pattern.to_pattern() == "MMMM d, y"
    end

    test "drops an era between fields with its separator" do
      assert "d MMMM G y" |> editable() |> Pattern.to_pattern() == "d MMMM y"
    end

    test "drops a timezone, or any other display part, with its separator" do
      assert "MMM d, y HH:mm zzzz" |> editable() |> Pattern.to_pattern() == "MMM d, y HH:mm"
      assert "QQQ y-MM-dd" |> editable() |> Pattern.to_pattern() == "y-MM-dd"
    end

    test "writes literal words back quoted, so the pattern reads the same" do
      parts = editable("EEEE, d 'de' MMMM 'de' y")
      assert parts |> Pattern.to_pattern() |> Pattern.parts() == parts
    end
  end

  test "typeable?/1 needs a year, a month and a day to type" do
    assert Pattern.typeable?(editable("EEEE, d MMM y"))
    refute Pattern.typeable?(editable("D y"))
  end

  describe "parse/4" do
    test "parses digits in the pattern's order" do
      assert Pattern.parse("08.12.2026 17:05", editable("dd.MM.y HH:mm"), @names, @today) ==
               {:ok, %{day: 8, month: 12, year: 2026, hour: 17, minute: 5}}
    end

    test "matches a month name ignoring case and accents, and by a unique prefix" do
      assert {:ok, %{month: 12}} = Pattern.parse("8 DECEMBRE 2026", editable("d MMMM y"), @names, @today)
      assert {:ok, %{month: 2}} = Pattern.parse("8 fev 2026", editable("d MMMM y"), @names, @today)
      assert {:ok, %{month: 12}} = Pattern.parse("8 déc. 2026", editable("d MMM y"), @names, @today)
    end

    test "takes a whole month name for its abbreviation" do
      assert {:ok, %{month: 12}} = Pattern.parse("8 decembre 2026", editable("d MMM y"), @names, @today)
      assert {:ok, %{month: 7}} = Pattern.parse("8 juillet 2026", editable("d MMM y"), @names, @today)
    end

    test "fails fast on a long run of spaces at a space separator" do
      text = "12/03/2026" <> String.duplicate(" ", 20_000) <> "x"
      regex = Pattern.parse_regex(editable("MM/dd/y hh:mm aa"))

      # Counts regex steps rather than time, so machine load cannot flake it. The regex fails in 16 steps at any length;
      # one splitting the spaces every possible way needs 65536 here and runs out.
      assert :re.run(text, regex.re_pattern, [:report_errors, match_limit: 1_000]) == :nomatch
    end

    test "fails fast on a long run of spaces after a name" do
      text = "8 déc." <> String.duplicate(" ", 20_000) <> "x"
      regex = Pattern.parse_regex(editable("d MMM y"))

      assert :re.run(text, regex.re_pattern, [:report_errors, match_limit: 1_000]) == :nomatch
    end

    test "reads names with spaces in them, typed with or without the spaces and dots" do
      names = %{@names | meridiems: ["a. m.", "p. m."]}

      for typed <- ["p. m.", "p. m.", "p.m.", "pm", "p"] do
        assert {:ok, %{meridiem: :pm}} = Pattern.parse("5:30 " <> typed, editable("h:mm a"), names, @today)
      end
    end

    test "reads a month name between literal words" do
      assert {:ok, %{day: 3, month: 12, year: 2026}} =
               Pattern.parse("3 de décembre de 2026", editable("d 'de' MMMM 'de' y"), @names, @today)
    end

    test "rejects a month prefix shared by several names" do
      assert Pattern.parse("8 ju 2026", editable("d MMMM y"), @names, @today) == :error
    end

    test "takes a month number in place of its name" do
      assert {:ok, %{month: 3}} = Pattern.parse("8 3 2026", editable("d MMMM y"), @names, @today)
    end

    test "reads AM and PM" do
      assert {:ok, %{hour: 5, meridiem: :pm}} = Pattern.parse("5:30 pm", editable("h:mm aa"), @names, @today)
    end

    test "places a two digit year within 80 years back and 20 ahead" do
      assert {:ok, %{year: 2046}} = Pattern.parse("1/1/46", editable("M/d/yy"), @names, @today)
      assert {:ok, %{year: 1947}} = Pattern.parse("1/1/47", editable("M/d/yy"), @names, @today)
    end

    test "reads a short year in a four digit year field as a year near today" do
      assert {:ok, %{year: 2026}} = Pattern.parse("08.12.26 17:30", editable("dd.MM.y HH:mm"), @names, @today)
      assert {:ok, %{year: 2006}} = Pattern.parse("08.12.6 17:30", editable("dd.MM.y HH:mm"), @names, @today)
      assert {:ok, %{year: 1947}} = Pattern.parse("08.12.47 17:30", editable("dd.MM.y HH:mm"), @names, @today)
    end

    test "rejects text that does not fit the pattern" do
      assert Pattern.parse("12/08", editable("MM/dd/y"), @names, @today) == :error
    end
  end

  test "editable/1 adds AM/PM to a 12-hour time that shows none" do
    assert Pattern.to_pattern(editable("MM/dd/y h:mm")) == "MM/dd/y h:mm a"
    assert Pattern.to_pattern(editable("MM/dd/y h:mm B")) == "MM/dd/y h:mm a"
    assert Pattern.to_pattern(editable("Bh:mm 'Uhr'")) == "h:mm a' Uhr'"
    assert Pattern.to_pattern(editable("MM/dd/y HH:mm")) == "MM/dd/y HH:mm"
    assert Pattern.to_pattern(editable("MM/dd/y h:mm a")) == "MM/dd/y h:mm a"
  end

  test "hint/2 labels each field and keeps the literals" do
    label = fn field, _run -> field |> Atom.to_string() |> String.upcase() end

    assert Pattern.hint(editable("EEEE, d 'de' MMMM 'de' y"), label) == "DAY de MONTH de YEAR"
  end

  test "mask_spec/4 describes digits, names and literals for the client, each field with its label" do
    label = fn _field, run -> run end

    assert Pattern.mask_spec(editable("MMM d, y h:mm aa"), @names, label, @today) == [
             %{t: "name", options: @names.months[3], number: true, label: "MMM"},
             %{t: "lit", v: " "},
             %{t: "num", len: 2, pad: false, max: 31, label: "d"},
             %{t: "lit", v: ", "},
             %{t: "num", len: 4, pad: false, max: 9999, century: 2026, label: "y"},
             %{t: "lit", v: " "},
             %{t: "num", len: 2, pad: false, max: 12, clamp: true, pm: true, label: "h"},
             %{t: "lit", v: ":"},
             %{t: "num", len: 2, pad: true, max: 59, label: "mm"},
             %{t: "lit", v: " "},
             %{t: "name", options: ["AM", "PM"], number: false, meridiem: true, label: "aa"}
           ]
  end
end
