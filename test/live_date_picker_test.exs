defmodule LiveDatePickerTest do
  use LiveDatePicker.ConnCase, async: true

  import Phoenix.LiveViewTest

  @to_separator ~s(<span class="text-base-content/30">)

  # Builds a FormField backed by a proper Phoenix form.
  # to_form/2 requires string keys when given a plain map.
  defp form_field(name, value) when is_atom(name) do
    Phoenix.Component.to_form(%{Atom.to_string(name) => value}, as: :form)[name]
  end

  describe "date_picker/1" do
    test "renders date input with placeholder when value is nil" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, nil)
        })

      assert html =~ "Enter Date"
    end

    test "opens on the current month when current_date is passed as nil" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, nil),
          current_date: nil
        })

      assert html =~ Calendar.strftime(Date.utc_today(), "%B %Y")
    end

    test "shows formatted date in text input when start date is set" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, ~D[2024-03-15])
        })

      assert html =~ ~s(value="03/15/2024")
    end

    test "does not render time inputs for Date type" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, nil)
        })

      refute html =~ ~s(data-unit="hour")
    end

    test "renders time inputs for DateTime type" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: DateTime,
          date_field: form_field(:date, nil)
        })

      assert html =~ ~s(data-unit="hour")
      assert html =~ ~s(data-unit="minute")
      assert html =~ ~s(data-unit="second")
    end

    test "renders AM/PM buttons for DateTime type with default 12-hour format" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: DateTime,
          date_field: form_field(:date, nil)
        })

      assert html =~ "AM"
      assert html =~ "PM"
    end

    test "renders single input without end_date_field" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, nil)
        })

      refute html =~ @to_separator
    end

    test "renders two inputs with 'to' separator when end_date_field is provided" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:start, nil),
          end_date_field: form_field(:end, nil)
        })

      assert html =~ @to_separator
      assert html =~ ~s(id="form_start-input")
      assert html =~ ~s(id="form_end-input")
    end

    test "shows formatted start and end dates in range mode" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:start, ~D[2024-03-01]),
          end_date_field: form_field(:end, ~D[2024-03-31])
        })

      assert html =~ ~s(value="03/01/2024")
      assert html =~ ~s(value="03/31/2024")
    end

    # assert_field_type only fires when end_date_field is also a FormField (even with nil value)
    test "raises ArgumentError when Date value given with DateTime type" do
      assert_raise ArgumentError, ~r/date_field value is not a DateTime/, fn ->
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: DateTime,
          date_field: form_field(:date, ~D[2024-01-15]),
          end_date_field: form_field(:end, nil)
        })
      end
    end

    test "raises ArgumentError when a limit is not of the picker's type" do
      assert_raise ArgumentError, ~r/min is not a DateTime/, fn ->
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: DateTime,
          date_field: form_field(:date, nil),
          min: ~D[2024-01-15]
        })
      end
    end

    test "raises ArgumentError when the date format is missing a date field" do
      assert_raise ArgumentError, ~r/has no year \(y\), day \(d\)\..*Did you mean "yyyyMMdd"\?/, fn ->
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, nil),
          date_format: "YYYYMMDD"
        })
      end
    end

    test "raises ArgumentError when the time format is missing a time field the picker selects" do
      render_time_format = fn time_format, seconds ->
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: DateTime,
          date_field: form_field(:date, nil),
          time_format: time_format,
          seconds: seconds
        })
      end

      assert_raise ArgumentError, ~r/has no minute \(m\)\./, fn -> render_time_format.("h a", false) end

      assert_raise ArgumentError, ~r/has no second \(s\)\. Add ss, or pass seconds=\{false\}/, fn ->
        render_time_format.("HH:mm", true)
      end

      assert render_time_format.("HH:mm", false) =~ "test-picker"
    end

    test "raises ArgumentError when DateTime value given with Date type" do
      assert_raise ArgumentError, ~r/date_field value is not a Date/, fn ->
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, ~U[2024-01-15 12:00:00Z]),
          end_date_field: form_field(:end, nil)
        })
      end
    end

    test "raises ArgumentError when end_date_field type mismatches date_field type" do
      assert_raise ArgumentError, ~r/expected both date_field and end_date_field values/, fn ->
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:start, ~D[2024-01-15]),
          end_date_field: form_field(:end, ~U[2024-01-20 00:00:00Z])
        })
      end
    end

    test "does not raise when both fields have nil values" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:start, nil),
          end_date_field: form_field(:end, nil)
        })

      assert html =~ "Enter Date"
    end

    test "does not raise when only the start field has a value in range mode" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:start, ~D[2024-01-15]),
          end_date_field: form_field(:end, nil)
        })

      assert html =~ ~s(value="01/15/2024")
    end
  end

  # ── CLDR calendar display ────────────────────────────────────────────────────
  #
  # The three calendar formatting functions default to CLDR-formatted strings:
  #   format_month_year → Localize.Date.to_string!(date, format: "MMMM yyyy") → "January 2024"
  #   format_week_day   → Localize.Date.to_string!(date, format: "E")          → "Sun", "Mon", …
  #   format_day        → Localize.Date.to_string!(date, format: "dd")         → "01", "31"
  #
  # All four format functions can be overridden by passing a 1-arity fn as an attr.
  # assign_new/2 in date_picker/1 skips the CLDR default when an override is present.
  #
  # Anchor: current_date = ~D[2024-01-01] (January 2024, week starts Sunday).
  # Calendar row 1: Dec 31 (Sun) … Jan 6 (Sat). Month contains days 01–31.

  describe "CLDR calendar display" do
    test "calendar header shows CLDR month and year" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          current_date: ~D[2024-01-01],
          date_field: form_field(:date, nil)
        })

      assert html =~ "January 2024"
    end

    test "calendar header uses the calendar year at a week-year boundary" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          current_date: ~D[2026-12-29],
          date_field: form_field(:date, nil)
        })

      assert html =~ "December 2026"
      refute html =~ "December 2027"
    end

    test "weekday column headers show CLDR abbreviated names" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          current_date: ~D[2024-01-01],
          date_field: form_field(:date, nil)
        })

      assert html =~ "Sun"
      assert html =~ "Mon"
      assert html =~ "Sat"
    end

    test "day cells are zero-padded" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          current_date: ~D[2024-01-01],
          date_field: form_field(:date, nil)
        })

      assert html =~ ~r/>\s*01\s*</
      assert html =~ ~r/>\s*31\s*</
    end

    test "a timezone in time_format is shown but not typed" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: DateTime,
          date_field: form_field(:date, ~U[2024-03-15 17:30:00Z]),
          timezone: "Etc/UTC",
          date_format: "MM/dd/y",
          time_format: "HH:mm z",
          seconds: false
        })

      assert html =~ ~s(value="03/15/2024 17:30 UTC")
      assert html =~ ~s(title="03/15/2024 17:30 UTC")
      assert html =~ ~s(data-edit-value="03/15/2024 17:30")
    end

    test "a custom date_format sets the shown text, and the typed text drops the weekday" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          date_field: form_field(:date, ~D[2024-03-15]),
          date_format: "EEEE, MMM d, y"
        })

      assert html =~ ~s(value="Friday, Mar 15, 2024")
      assert html =~ ~s(data-edit-value="Mar 15, 2024")
      assert html =~ "Month DD, YYYY"
    end

    test "custom format_month_year overrides calendar header" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          current_date: ~D[2024-01-01],
          date_field: form_field(:date, nil),
          format_month_year: fn _date -> "Custom Header" end
        })

      assert html =~ "Custom Header"
      refute html =~ "January 2024"
    end

    test "custom format_day overrides day cell display" do
      html =
        render_component(&LiveDatePicker.date_picker/1, %{
          id: "test-picker",
          type: Date,
          current_date: ~D[2024-01-01],
          date_field: form_field(:date, nil),
          format_day: fn date -> "x#{date.day}" end
        })

      assert html =~ ~r/>\s*x1\s*</
      assert html =~ ~r/>\s*x31\s*</
    end
  end
end
