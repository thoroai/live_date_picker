defmodule LiveDatePicker.ComponentTest do
  use LiveDatePicker.ConnCase, async: true

  import Phoenix.LiveViewTest

  # Formatted date using the default date format (MM/dd/yyyy)
  defp fmt(%Date{} = date) do
    month = date.month |> to_string() |> String.pad_leading(2, "0")
    day = date.day |> to_string() |> String.pad_leading(2, "0")
    "#{month}/#{day}/#{date.year}"
  end

  # Asserts the highlight markers the calendar puts on the day cells spanning
  # first..last, and that the days either side of the range are unmarked.
  #
  # These must be matched as CSS class selectors, not as substrings of the
  # rendered HTML: every cell unconditionally carries the Tailwind variant class
  # `group-[.date-in-range]:bg-primary-400`, so `html =~ "date-in-range"` is true
  # even when nothing is selected.
  defp assert_range_marked(view, %Date{} = first, %Date{} = last) do
    assert has_element?(view, "button.first-date.date-in-range[value='#{first}']")
    assert has_element?(view, "button.last-date.date-in-range[value='#{last}']")

    for day <- Date.range(Date.add(first, 1), Date.add(last, -1)) do
      assert has_element?(view, "button.date-in-range[value='#{day}']")
    end

    refute has_element?(view, "button.date-in-range[value='#{Date.add(first, -1)}']")
    refute has_element?(view, "button.date-in-range[value='#{Date.add(last, 1)}']")
  end

  # ── Initial value tests ─────────────────────────────────────────────────────
  #
  # These verify that the picker correctly reflects values the parent passes
  # when the component is first mounted. Configured via URL params so the
  # host LiveView's handle_params sets the form field values on mount.

  describe "initial Date values from parent" do
    test "start input shows placeholder when no date is set", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker")

      assert html =~ "Enter Date"
      refute html =~ ~r/value="\d{2}\/\d{2}\/\d{4}"/
    end

    test "start input shows formatted date when parent sets a Date value", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker?start=2024-03-15")

      assert html =~ ~s(value="#{fmt(~D[2024-03-15])}")
    end

    test "end input shows placeholder when range is enabled but end is not set", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker?start=2024-01-10&range")

      assert html =~ ~s(value="#{fmt(~D[2024-01-10])}")
      assert html =~ "Enter Date"
    end

    test "both inputs show formatted dates for a complete Date range", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker?start=2024-01-10&end=2024-01-20&range")

      assert html =~ ~s(value="#{fmt(~D[2024-01-10])}")
      assert html =~ ~s(value="#{fmt(~D[2024-01-20])}")
    end

    test "range highlight CSS is applied for a complete Date range", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-01-10&end=2024-01-20&range")

      assert_range_marked(view, ~D[2024-01-10], ~D[2024-01-20])
    end

    test "range still renders when end date precedes start date (values are swapped)", %{conn: conn} do
      # end < start → component swaps internally so range highlight still appears
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-01-20&end=2024-01-10&range")

      assert_range_marked(view, ~D[2024-01-10], ~D[2024-01-20])
    end
  end

  describe "initial DateTime values from parent" do
    test "start input shows formatted date for a DateTime value", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker?type=datetime&start=2024-03-15T00:00:00Z")

      assert html =~ "03/15/2024"
    end

    test "time inputs are populated when start DateTime is set", %{conn: conn} do
      # 14:30:45 UTC in default h12 format = 2:30:45 PM
      {:ok, _view, html} = live(conn, "/test/date-picker?type=datetime&start=2024-01-15T14:30:45Z")

      assert html =~ ~s(data-unit="hour")
      assert html =~ ~s(value="02")
      assert html =~ ~s(value="30")
      assert html =~ ~s(value="45")
    end

    test "DateTime range shows time pickers for both fields", %{conn: conn} do
      {:ok, _view, html} =
        live(
          conn,
          "/test/date-picker?type=datetime&start=2024-01-10T10:00:00Z&end=2024-01-20T11:00:00Z&range"
        )

      assert html =~ ~s(data-field="date_field")
      assert html =~ ~s(data-field="end_date_field")
    end
  end

  # ── Parent update tests ──────────────────────────────────────────────────────
  #
  # These verify that when the parent LiveView updates a FormField value (as it
  # would after a form submission, server event, or programmatic change), the
  # picker reflects the new value.
  #
  # live_patch changes the URL params, triggering handle_params on the host
  # LiveView, which re-assigns the form fields and causes LiveCalendarInput's
  # update/2 to run with the new values.

  describe "parent-driven Date updates" do
    test "start input updates when parent sets a date on nil field", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker")

      render_patch(view, "/test/date-picker?start=2024-06-01")

      assert render(view) =~ ~s(value="#{fmt(~D[2024-06-01])}")
    end

    test "start input updates when parent changes the date to an earlier value", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-07-04")

      render_patch(view, "/test/date-picker?start=2024-03-15")

      html = render(view)
      assert html =~ ~s(value="#{fmt(~D[2024-03-15])}")
      refute html =~ ~s(value="#{fmt(~D[2024-07-04])}")
    end

    test "end input populates and start is preserved when parent sets end date", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-01-10&range")

      render_patch(view, "/test/date-picker?start=2024-01-10&end=2024-01-20&range")

      html = render(view)
      assert html =~ ~s(value="#{fmt(~D[2024-01-10])}")
      assert html =~ ~s(value="#{fmt(~D[2024-01-20])}")
    end

    test "range highlight appears after parent sets both start and end dates", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range")

      render_patch(view, "/test/date-picker?start=2024-01-10&end=2024-01-20&range")

      assert_range_marked(view, ~D[2024-01-10], ~D[2024-01-20])
    end

    test "highlights only the end when the parent sets an end date without a start", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-01-10&end=2024-01-20&range")

      render_patch(view, "/test/date-picker?end=2024-01-25&range")

      assert has_element?(view, "button.first-date.last-date[value='2024-01-25']")
      refute has_element?(view, "button.date-in-range:not([value='2024-01-25'])")
    end

    test "end date updates while start remains unchanged", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-01-10&end=2024-01-20&range")

      render_patch(view, "/test/date-picker?start=2024-01-10&end=2024-01-25&range")

      html = render(view)
      assert html =~ ~s(value="#{fmt(~D[2024-01-10])}")
      assert html =~ ~s(value="#{fmt(~D[2024-01-25])}")
    end
  end

  describe "parent-driven DateTime updates" do
    test "start input updates when parent changes DateTime value", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&start=2024-06-01T00:00:00Z")

      render_patch(view, "/test/date-picker?type=datetime&start=2024-03-15T00:00:00Z")

      assert render(view) =~ "03/15/2024"
    end
  end

  # ── State preservation tests (regression for 4e5893f) ───────────────────────
  #
  # When the parent LiveView re-renders without changing form field values,
  # the component should preserve its internal state (calendar month position,
  # in-progress range selection).

  # ── User timezone preference tests ──────────────────────────────────────────
  #
  # These verify that when the parent provides user preferences with a non-UTC
  # timezone, the picker:
  #   (a) displays DateTimes in the user's local timezone, and
  #   (b) always stores the UTC value in the hidden form input for submission.
  #
  # America/New_York in January is UTC-5 (EST).
  # Test anchor: ~U[2024-01-15T18:00:00Z] = 13:00 EST = "01:00:00 PM" (h12).

  describe "user timezone preference" do
    test "DateTime is displayed in user's preferred timezone", %{conn: conn} do
      {:ok, _view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T18:00:00Z&tz=America/New_York")

      assert html =~ "01:00:00 PM"
      refute html =~ "06:00:00 PM"
    end

    test "hidden form input carries UTC value when timezone preference is non-UTC", %{conn: conn} do
      {:ok, _view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T18:00:00Z&tz=America/New_York")

      assert html =~ "2024-01-15T18:00:00Z"
      refute html =~ "2024-01-15T13:00:00"
    end

    test "parent updating DateTime preserves UTC-to-local conversion", %{conn: conn} do
      # 22:00 UTC = 17:00 EST = "05:00:00 PM"
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T22:00:00Z&tz=America/New_York")

      assert html =~ "05:00:00 PM"

      # 15:00 UTC = 10:00 EST = "10:00:00 AM"
      render_patch(view, "/test/date-picker?type=datetime&start=2024-01-15T15:00:00Z&tz=America/New_York")

      updated_html = render(view)
      assert updated_html =~ "10:00:00 AM"
      assert updated_html =~ "2024-01-15T15:00:00Z"
      refute updated_html =~ "05:00:00 PM"
    end

    test "hidden input updates to new UTC value when parent changes DateTime", %{conn: conn} do
      # Start with a later date so the patch (to an earlier date) avoids the non-range swap.
      # 21:00 UTC on Jan 20 = 16:00 EST = "04:00:00 PM"
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-20T21:00:00Z&tz=America/New_York")

      # 18:00 UTC on Jan 15 = 13:00 EST = "01:00:00 PM"
      render_patch(view, "/test/date-picker?type=datetime&start=2024-01-15T18:00:00Z&tz=America/New_York")

      html = render(view)
      assert html =~ "01:00:00 PM"
      assert html =~ "2024-01-15T18:00:00Z"
      refute html =~ "2024-01-20T21:00:00Z"
    end

    test "timezone shift applies across a date boundary", %{conn: conn} do
      # 03:00 UTC on Jan 16 = 22:00 EST on Jan 15 (previous calendar day)
      {:ok, _view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-16T03:00:00Z&tz=America/New_York")

      assert html =~ "10:00:00 PM"
      assert html =~ "2024-01-16T03:00:00Z"
    end
  end

  # ── Caller-owned timezone tests ─────────────────────────────────────────────
  #
  # A `Phoenix.HTML.FormField` given to the `timezone` attribute makes the
  # caller the owner of the timezone: the picker renders a select that is an
  # ordinary input of the caller's form, so the caller handles the change.
  #
  # Changing the timezone preserves the *wall clock*: the reader keeps the
  # 3:00 PM they picked, which in a new timezone is a different instant, so the
  # committed UTC moves and the form is notified so it can pick the new value up.
  #
  # Test anchor: ~U[2024-01-15T22:00:00Z] = 15:00 MST (America/Denver, UTC-7)
  # = "03:00:00 PM" (h12). The same wall clock in America/New_York (UTC-5 in
  # January) is ~U[2024-01-15T20:00:00Z].

  describe "timezone as a form field" do
    setup %{conn: conn} do
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T22:00:00Z&tz_field=America/Denver")

      %{view: view, html: html}
    end

    test "renders the timezone select as an input of the caller's form", %{view: view} do
      assert has_element?(view, "form#picker-form select#test-date-picker-tz[name='test[timezone]']")
      assert has_element?(view, "#test-date-picker-tz option[value='America/Denver'][selected]")
    end

    test "displays the wall clock of the field's timezone", %{html: html} do
      assert html =~ "03:00:00 PM"
      refute html =~ "10:00:00 PM"
    end

    test "changing the timezone keeps the wall clock", %{view: view} do
      change_timezone(view, "America/New_York")

      assert render(view) =~ "03:00:00 PM"
    end

    test "changing the timezone shifts the committed UTC value", %{view: view} do
      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T22:00:00Z']")

      change_timezone(view, "America/New_York")

      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T20:00:00Z']")
    end

    test "notifies the form so it can pick the shifted value up", %{view: view} do
      change_timezone(view, "America/New_York")

      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})
    end

    test "a timezone on the same offset changes nothing and notifies nothing", %{view: view} do
      # America/Phoenix is UTC-7 all year, which is America/Denver's offset in January.
      change_timezone(view, "America/Phoenix")

      assert render(view) =~ "03:00:00 PM"
      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T22:00:00Z']")
      refute_push_event(view, "notify_changed", %{field: "#test_start_date"})
    end

    test "keeps the wall clock when the caller sends the timezone with the same instant", %{conn: conn} do
      # A submit-only form sends the new timezone together with the old UTC value. The value the caller started with
      # has sub-second precision, which the picker drops, so it is the same value to the picker but not the same struct.
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T22:00:00.123Z&tz_field=America/Denver")

      change_form(view, html, %{"timezone" => "America/New_York"})

      assert render(view) =~ "03:00:00 PM"
      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T20:00:00Z']")
    end

    test "a timezone change from the picker's select shifts the value before the form sends it", %{view: view} do
      html =
        view |> with_target("#test-date-picker") |> render_hook("change_timezone", %{"timezone" => "America/New_York"})

      assert html =~ "03:00:00 PM"
      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T20:00:00Z']")
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})

      # A submit-only form then sends the shifted value with the new timezone.
      change_form(view, html, %{"timezone" => "America/New_York"})

      assert render(view) =~ "03:00:00 PM"
      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T20:00:00Z']")
    end

    test "names the timezone input for the hook to forward its changes", %{view: view} do
      assert has_element?(view, "#test-date-picker[data-timezone-name='test[timezone]']")
    end

    test "a timezone change from the picker's select ignores unknown timezones", %{view: view} do
      view |> with_target("#test-date-picker") |> render_hook("change_timezone", %{"timezone" => "Mordor/Barad-dur"})

      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T22:00:00Z']")
      refute_push_event(view, "notify_changed", %{field: "#test_start_date"})
    end

    test "a timezone the picker does not offer falls back to the default", %{conn: conn} do
      {:ok, _view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T22:00:00Z&tz_field=Mordor/Barad-dur")

      assert html =~ "10:00:00 PM"
    end

    test "a wall clock that the new timezone does not have does not crash", %{conn: conn} do
      # 02:30 on 2024-03-10 does not exist in America/New_York: the hour is skipped for DST.
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-03-10T02:30:00Z&tz_field=Etc/UTC")

      assert html =~ "02:30:00 AM"

      change_timezone(view, "America/New_York")

      assert has_element?(view, "input[name='test[start_date]'][value='2024-03-10T07:00:00Z']")
    end

    test "shifts both bounds of a range", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&start=2024-01-15T22:00:00Z&end=2024-01-16T02:00:00Z&tz_field=America/Denver"
        )

      change_timezone(view, "America/New_York")

      assert has_element?(view, "input[name='test[start_date]'][value='2024-01-15T20:00:00Z']")
      assert has_element?(view, "input[name='test[end_date]'][value='2024-01-16T00:00:00Z']")
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})
      assert_push_event(view, "notify_changed", %{field: "#test_end_date"})
    end

    # The report in PR #4262: the end bound's wall clock slid by the offset while the start's held.
    # It needs a range changed by a day click, and a timezone change that carries the picker's
    # hidden inputs the way a browser's form serialisation does.
    test "a timezone change after a day click keeps both wall clocks", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&start=2024-01-03T00:00:00Z&end=2024-01-03T09:42:09Z&tz_field=Etc/UTC"
        )

      view |> element("#test_start_date-input") |> render_click()
      html = view |> element("[phx-click=select_date][value='2024-01-01']") |> render_click()
      html = change_form(view, html, %{})

      # Etc/GMT-1 is UTC+1: the value behind the option labelled "Etc/GMT+1".
      html = change_form(view, html, %{"timezone" => "Etc/GMT-1"})

      assert html =~ "01/01/2024 12:00:00 AM"
      assert html =~ "01/03/2024 09:42:09 AM"
      refute html =~ "10:42:09 AM"
      assert hidden_value(html, "start_date") == "2023-12-31T23:00:00Z"
      assert hidden_value(html, "end_date") == "2024-01-03T08:42:09Z"
    end
  end

  # ── Range bounds vs. the caller's form ──────────────────────────────────────
  #
  # A click can move one bound, or both when it swaps them. Whatever moves has to be notified, or the
  # picker's hidden inputs end up ahead of the caller's own state and some later, unrelated form
  # event flushes the difference.

  describe "range bounds stay in step with the caller's form" do
    test "a day click moves only the bound being edited and notifies only it", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&start=2024-01-03T00:00:00Z&end=2024-01-03T09:42:09Z&tz_field=Etc/UTC"
        )

      view |> element("#test_start_date-input") |> render_click()
      html = view |> element("[phx-click=select_date][value='2024-01-01']") |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-01T00:00:00Z"
      assert hidden_value(html, "end_date") == "2024-01-03T09:42:09Z"
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})
      refute_push_event(view, "notify_changed", %{field: "#test_end_date"})
    end

    # With no end field there is no second bound to notify: `commit_field_value/2` computes nil for
    # it (its selected date is nil, and a DateTime picker's partial input short circuits), and
    # `maybe_notify_form_change/2` drops that commit rather than pushing for a field that isn't there.
    test "a day click on a picker with no end field notifies only the one bound", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-03T09:42:09Z&tz_field=Etc/UTC")

      html = view |> element("[phx-click=select_date][value='2024-01-01']") |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-01T09:42:09Z"
      refute has_element?(view, "input[type=hidden][name='test[end_date]']")
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})
      refute_push_event(view, "notify_changed", %{field: "#test_end_date"})
    end

    test "a caller round trip after a day click changes nothing", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&start=2024-01-03T00:00:00Z&end=2024-01-03T09:42:09Z&tz_field=Etc/UTC"
        )

      view |> element("#test_start_date-input") |> render_click()
      clicked = view |> element("[phx-click=select_date][value='2024-01-01']") |> render_click()
      settled = change_form(view, clicked, %{})

      assert hidden_value(settled, "start_date") == hidden_value(clicked, "start_date")
      assert hidden_value(settled, "end_date") == hidden_value(clicked, "end_date")
      assert settled =~ "01/01/2024 12:00:00 AM"
      assert settled =~ "01/03/2024 09:42:09 AM"
    end

    test "an end picked before the start swaps the bounds and notifies both", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&start=2024-01-10T00:00:00Z&end=2024-01-20T09:00:00Z&tz_field=Etc/UTC"
        )

      view |> element("#test_end_date-input") |> render_click()
      html = view |> element("[phx-click=select_date][value='2024-01-05']") |> render_click()

      # Each bound keeps its own time across the swap.
      assert hidden_value(html, "start_date") == "2024-01-05T00:00:00Z"
      assert hidden_value(html, "end_date") == "2024-01-10T09:00:00Z"
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})
      assert_push_event(view, "notify_changed", %{field: "#test_end_date"})
    end

    test "a start picked after the end opens the end", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?range&start=2024-01-10&end=2024-01-20")

      view |> element("#test_start_date-input") |> render_click()
      view |> element("[phx-click=select_date][value='2024-01-25']") |> render_click()

      assert has_element?(view, "button.first-date.last-date[value='2024-01-25']")
      refute has_element?(view, "button.date-in-range:not([value='2024-01-25'])")
      assert_push_event(view, "notify_changed", %{field: "#test_end_date"})
    end

    test "a day click on a finished range starts a fresh range", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10&end=2024-01-20")

      refute has_element?(view, "[data-anchor]")

      view |> element("[phx-click=select_date][value='2024-01-15']") |> render_click()

      assert has_element?(view, "button.first-date.last-date[value='2024-01-15']")
      assert has_element?(view, "[data-anchor][value='2024-01-15']")

      view |> element("[phx-click=select_date][value='2024-01-17']") |> render_click()

      assert_range_marked(view, ~D[2024-01-15], ~D[2024-01-17])
      refute has_element?(view, "[data-anchor]")
    end
  end

  describe "editing one bound" do
    test "clicking the end input makes the next day click set the end", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10&end=2024-01-20")

      view |> element("#test_end_date-input") |> render_click()
      view |> element("[phx-click=select_date][value='2024-01-25']") |> render_click()

      assert_range_marked(view, ~D[2024-01-10], ~D[2024-01-25])
    end

    test "clearing the end leaves the range open at the end", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10&end=2024-01-20")

      html = view |> element("button[aria-label='Clear end date']") |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-10"
      assert hidden_value(html, "end_date") in [nil, ""]
      assert has_element?(view, "#test_end_date-input[placeholder='No end']")
      assert_push_event(view, "notify_changed", %{field: "#test_end_date"})
    end

    test "clearing the start leaves the range open at the start", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10&end=2024-01-20")

      html = view |> element("button[aria-label='Clear start date']") |> render_click()

      assert hidden_value(html, "start_date") in [nil, ""]
      assert hidden_value(html, "end_date") == "2024-01-20"
      assert has_element?(view, "#test_start_date-input[placeholder='No start']")
      assert has_element?(view, "button.first-date.last-date[value='2024-01-20']")
    end
  end

  describe "quick times" do
    test "a quick time sets that bound's time and keeps its date", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&start=2024-01-10T05:00:00Z&tz_static=Etc/UTC")

      html =
        view
        |> element("[phx-click=quick_time][phx-value-field=date_field][phx-value-time=start_of_day]")
        |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-10T00:00:00Z"
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})
    end
  end

  describe "month and year panel" do
    test "picking a month and year moves the calendar there", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker")

      view |> element("button[phx-value-year='2020']") |> render_click()
      assert render(view) =~ "January 2020"

      render_hook(with_target(view, "#test-date-picker"), "goto_month", %{year: 2020, month: 6})
      assert render(view) =~ "June 2020"
    end

    test "a month or year the panel does not offer is ignored", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?min=2023-12-10&max=2024-01-20")
      picker = with_target(view, "#test-date-picker")

      for {year, month} <- [{2022, 6}, {2025, 1}, {2024, 13}, {String.duplicate("9", 10_000), 1}] do
        render_hook(picker, "goto_month", %{year: year, month: month})
        assert render(view) =~ "January 2024"
      end
    end

    test "a year whose showing month is outside the limits moves to the limit", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?min=2023-12-10&max=2024-01-20")

      view |> element("#test-date-picker-month-year-panel button", "2023") |> render_click()
      assert render(view) =~ "December 2023"

      view |> element("#test-date-picker-month-year-panel button", "2024") |> render_click()
      assert render(view) =~ "January 2024"
    end

    test "months without a pickable day are disabled", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?min=2023-12-10&max=2024-01-20")

      refute has_element?(view, "#test-date-picker-month-year-panel button[disabled]", "January")
      assert has_element?(view, "#test-date-picker-month-year-panel button[disabled]", "February")
      assert has_element?(view, "#test-date-picker-month-year-panel button", "2023")
      refute has_element?(view, "#test-date-picker-month-year-panel button", "2022")
    end
  end

  test "a malformed day from the client is ignored", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/test/date-picker?range")

    render_hook(with_target(view, "#test-date-picker"), "select_date", %{value: "not-a-date"})

    refute has_element?(view, "button.date-in-range")
  end

  describe "typing a date" do
    test "a typed range commits like picked days, with default times", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "start", text: "01/10/2024 09:15:00 AM"})
      assert_reply(view, %{valid: true})
      html = render_hook(picker, "type_date", %{bound: "end", text: "01/20/2024 05:30:00 PM"})

      assert hidden_value(html, "start_date") == "2024-01-10T09:15:00Z"
      assert hidden_value(html, "end_date") == "2024-01-20T17:30:00Z"
      assert_range_marked(view, ~D[2024-01-10], ~D[2024-01-20])
    end

    test "a typed end before the start is rejected and leaves the start alone", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10")

      html = render_hook(with_target(view, "#test-date-picker"), "type_date", %{bound: "end", text: "01/05/2024"})

      assert_reply(view, %{valid: false})
      assert html =~ "Must be after the start"
      assert hidden_value(html, "start_date") == "2024-01-10"
    end

    test "a typed start after the end starts the range over, as a clicked one does", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&start=2024-01-01T08:00:00Z&end=2024-01-05T16:00:00Z&tz_static=Etc/UTC"
        )

      html =
        render_hook(with_target(view, "#test-date-picker"), "type_date", %{bound: "start", text: "01/10/2024 09:15:00 AM"})

      assert_reply(view, %{valid: true})
      assert hidden_value(html, "start_date") == "2024-01-10T09:15:00Z"
      assert hidden_value(html, "end_date") in [nil, ""]
    end

    test "a form value that replaces a bound's invalid text clears it", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")

      html = render_hook(with_target(view, "#test-date-picker"), "type_date", %{bound: "start", text: "02/31/2024"})
      html = change_form(view, html, %{"start_date" => "2024-03-01T00:00:00Z"})

      assert hidden_value(html, "start_date") == "2024-03-01T00:00:00Z"
      refute has_element?(view, "#test_start_date-error")
    end

    test "a caller that reads the invalid text as nil keeps the last valid value", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&start=2024-01-10T00:00:00Z&tz_static=Etc/UTC")

      picker = with_target(view, "#test-date-picker")
      html = render_hook(picker, "type_date", %{bound: "start", text: "02/31/2024"})
      change_form(view, html, %{"start_date" => ""})
      html = render_hook(picker, "cancel_typing", %{bound: "start"})

      assert hidden_value(html, "start_date") == "2024-01-10T00:00:00Z"
    end

    test "a rejected end is taken once a typed start puts it back in order", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "end", text: "01/05/2024"})
      html = render_hook(picker, "type_date", %{bound: "start", text: "01/01/2024"})

      refute html =~ "Must be after the start"
      assert hidden_value(html, "start_date") == "2024-01-01"
      assert hidden_value(html, "end_date") == "2024-01-05"
    end

    test "a rejected end that is still out of order keeps its error", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "end", text: "01/05/2024"})
      html = render_hook(picker, "type_date", %{bound: "start", text: "01/08/2024"})

      assert html =~ "Must be after the start"
      assert hidden_value(html, "end_date") == "invalid"
    end

    test "text longer than any date is turned away without being kept", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10")

      html =
        render_hook(with_target(view, "#test-date-picker"), "type_date", %{
          bound: "end",
          text: String.duplicate("1", 101)
        })

      assert_reply(view, %{valid: false})
      refute html =~ String.duplicate("1", 101)
    end

    test "a typed hour 00 on a 12-hour clock is read as 12", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "start", text: "12/03/2026 00:00:00 AM"})
      assert_reply(view, %{valid: true})
      html = render_hook(picker, "type_date", %{bound: "end", text: "12/03/2026 00:30:00 PM"})
      assert_reply(view, %{valid: true})

      assert hidden_value(html, "start_date") == "2026-12-03T00:00:00Z"
      assert hidden_value(html, "end_date") == "2026-12-03T12:30:00Z"
    end

    test "a typed afternoon hour on a 12-hour clock is read as PM, as the mask reads it", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&tz_static=Etc/UTC")

      html =
        render_hook(with_target(view, "#test-date-picker"), "type_date", %{bound: "start", text: "12/08/2026 15:30:00 AM"})

      assert_reply(view, %{valid: true})
      assert hidden_value(html, "start_date") == "2026-12-08T15:30:00Z"
    end

    test "a date typed without its time takes the clicked day's default time", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "start", text: "12/03/2026"})
      assert_reply(view, %{valid: true})
      html = render_hook(picker, "select_date", %{value: "2026-12-10"})

      assert hidden_value(html, "start_date") == "2026-12-03T00:00:00Z"
      assert hidden_value(html, "end_date") == "2026-12-10T23:59:59Z"

      render_hook(picker, "select_date", %{value: "2026-12-01"})
      render_hook(picker, "type_date", %{bound: "end", text: "12/05/2026"})
      assert_reply(view, %{valid: true})
      html = render(view)

      assert hidden_value(html, "start_date") == "2026-12-01T00:00:00Z"
      assert hidden_value(html, "end_date") == "2026-12-05T23:59:59Z"
    end

    test "a typed end on the start's day is rejected only when its time is earlier", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&start=2024-01-10T12:00:00Z&tz_static=Etc/UTC")

      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "end", text: "01/10/2024 11:00:00 AM"})
      assert_reply(view, %{valid: false})

      html = render_hook(picker, "type_date", %{bound: "end", text: "01/10/2024 12:00:00 PM"})
      assert_reply(view, %{valid: true})
      assert hidden_value(html, "end_date") == "2024-01-10T12:00:00Z"
    end

    test "invalid text stays in the input with what is wrong with it", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&start=2024-01-10&max=2024-01-31")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "start", text: "02/31/2024"})
      assert_reply(view, %{valid: false})
      assert has_element?(view, "#test_start_date-input[aria-invalid][value='02/31/2024']")
      assert has_element?(view, "#test_start_date-error", "That date does not exist")

      render_hook(picker, "type_date", %{bound: "start", text: "02/10/2024"})
      assert has_element?(view, "#test_start_date-error", "Latest is 01/31/2024")

      render_hook(picker, "type_date", %{bound: "start", text: "02/10"})
      assert has_element?(view, "#test_start_date-error", "Enter the date as MM/DD/YYYY")
    end

    test "invalid text goes to the form, so the caller's changeset fails rather than keeping the old value", %{
      conn: conn
    } do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&start=2024-01-10T00:00:00Z&tz_field=Etc/UTC")

      html =
        view
        |> with_target("#test-date-picker")
        |> render_hook("type_date", %{bound: "start", text: "02/31/2024 09:00:00 AM"})

      assert hidden_value(html, "start_date") == "invalid"
      assert_push_event(view, "notify_changed", %{field: "#test_start_date"})

      # The caller's form takes the text back as a value it could not cast; the typed reason still shows.
      html = change_form(view, html, %{})
      assert hidden_value(html, "start_date") == "invalid"
      assert has_element?(view, "#test_start_date-error", "That date does not exist")
    end

    test "Escape puts the last valid value back in the input and the form", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&start=2024-01-10T00:00:00Z&tz_field=Etc/UTC")

      picker = with_target(view, "#test-date-picker")

      html = render_hook(picker, "type_date", %{bound: "start", text: "02/31/2024 09:00:00 AM"})
      change_form(view, html, %{})
      html = render_hook(picker, "cancel_typing", %{bound: "start"})
      assert hidden_value(html, "start_date") == "2024-01-10T00:00:00Z"
      change_form(view, html, %{})

      refute has_element?(view, "#test_start_date-input[aria-invalid]")
      refute has_element?(view, "#test_start_date-error")
    end

    test "a day picked for one bound keeps the other bound's invalid text", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_field=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      html = render_hook(picker, "type_date", %{bound: "start", text: "02/31/2024 09:00:00 AM"})
      change_form(view, html, %{})
      render_hook(picker, "edit_bound", %{bound: "end"})
      html = render_hook(picker, "select_date", %{value: "2024-02-20"})

      assert hidden_value(html, "start_date") == "invalid"
      assert hidden_value(html, "end_date") == "2024-02-20T23:59:59Z"
      assert has_element?(view, "#test_start_date-error", "That date does not exist")
    end

    test "each bound keeps its own invalid text", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "start", text: "02/31/2024 09:00:00 AM"})
      html = render_hook(picker, "type_date", %{bound: "end", text: "02/30/2024 09:00:00 AM"})

      assert hidden_value(html, "start_date") == "invalid"
      assert hidden_value(html, "end_date") == "invalid"
      assert has_element?(view, "#test_start_date-error", "That date does not exist")
      assert has_element?(view, "#test_end_date-error", "That date does not exist")
    end

    test "a caller's changeset error shows under the input", %{conn: conn} do
      {:ok, view, html} = live(conn, "/test/date-picker?type=datetime&range&tz_field=Etc/UTC")

      change_form(view, html, %{"start_date" => "not a date"})

      assert has_element?(view, "#test_start_date-input[aria-invalid]")
      assert has_element?(view, "#test_start_date-error", "is invalid")
    end

    test "a typed time with the seconds left out is on the minute", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&no_seconds&tz_static=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      render_hook(picker, "type_date", %{bound: "start", text: "01/10/2024 09:15 AM"})
      html = render_hook(picker, "type_date", %{bound: "end", text: "01/20/2024 05:30 PM"})

      assert hidden_value(html, "end_date") == "2024-01-20T17:30:00Z"
    end
  end

  describe "min and max" do
    test "days outside the limits are disabled and ignored", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range&min=2024-01-10&max=2024-01-20")

      assert has_element?(view, "button[value='2024-01-09'][disabled]")
      assert has_element?(view, "button[value='2024-01-21'][disabled]")
      refute has_element?(view, "button[value='2024-01-10'][disabled]")

      render_hook(with_target(view, "#test-date-picker"), "select_date", %{value: "2024-01-05"})

      refute has_element?(view, "button.date-in-range")
    end

    test "the month arrows stop at the limits", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?min=2024-01-10&max=2024-02-20")

      assert has_element?(view, "button[phx-click=prev_month][disabled]")
      refute has_element?(view, "button[phx-click=next_month][disabled]")
    end

    test "a time before min snaps to min", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&min=2024-01-10T10:30:00Z&tz_static=Etc/UTC")

      html = view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-10T10:30:00Z"
      assert html =~ "01/10/2024 10:30:00 AM"
    end

    test "a time after max snaps to max", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&range&max=2024-01-20T15:00:00Z&tz_static=Etc/UTC")

      view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()
      html = view |> element("[phx-click=select_date][value='2024-01-20']") |> render_click()

      assert hidden_value(html, "end_date") == "2024-01-20T15:00:00Z"
      assert has_element?(view, "input[data-field=end_date_field][data-unit=hour][value='03']")
    end
  end

  describe "without seconds" do
    test "renders no seconds input and shows minutes only", %{conn: conn} do
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&no_seconds&start=2024-01-10T05:30:00Z&tz_static=Etc/UTC")

      refute has_element?(view, "input[data-unit=second]")
      assert html =~ "01/10/2024 05:30 AM"
    end

    test "Now commits the whole minute", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, "/test/date-picker?type=datetime&no_seconds&start=2024-01-10T05:30:00Z&tz_static=Etc/UTC")

      html =
        view
        |> element("[phx-click=quick_time][phx-value-field=date_field][phx-value-time=now]")
        |> render_click()

      assert hidden_value(html, "start_date") =~ ~r/^2024-01-10T\d{2}:\d{2}:00Z$/
    end

    test "a typed hour and minute commit on the whole minute", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&no_seconds&tz_static=Etc/UTC")
      picker = with_target(view, "#test-date-picker")

      view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()
      render_hook(picker, "select_time", %{unit: "hour", field: "date_field", value: "3"})
      html = render_hook(picker, "select_time", %{unit: "minute", field: "date_field", value: "15"})

      assert hidden_value(html, "start_date") == "2024-01-10T03:15:00Z"
    end

    test "a time edit drops the hidden seconds, but an end keeps :59", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&no_seconds&tz_static=Etc/UTC" <>
            "&start=2024-01-10T09:42:09Z&end=2024-01-12T23:59:59Z"
        )

      picker = with_target(view, "#test-date-picker")

      html = render_hook(picker, "select_time", %{unit: "hour", field: "date_field", value: "10"})
      assert hidden_value(html, "start_date") == "2024-01-10T10:42:00Z"

      html = render_hook(picker, "select_time", %{unit: "hour", field: "end_date_field", value: "10"})
      assert hidden_value(html, "end_date") == "2024-01-12T22:59:59Z"
    end

    test "a retyped end keeps its hidden :59 only for the time it showed", %{conn: conn} do
      {:ok, view, _html} =
        live(
          conn,
          "/test/date-picker?type=datetime&range&no_seconds&tz_static=Etc/UTC" <>
            "&start=2024-01-10T09:00:00Z&end=2024-01-12T23:59:59Z"
        )

      picker = with_target(view, "#test-date-picker")

      html = render_hook(picker, "type_date", %{bound: "end", text: "01/13/2024 11:59 PM"})
      assert hidden_value(html, "end_date") == "2024-01-13T23:59:59Z"

      html = render_hook(picker, "type_date", %{bound: "end", text: "01/13/2024 11:58 PM"})
      assert hidden_value(html, "end_date") == "2024-01-13T23:58:00Z"
    end
  end

  describe "default times" do
    test "the first day click with no times set commits only the start, at the start of the day", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")

      html = view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-10T00:00:00Z"
      assert hidden_value(html, "end_date") in [nil, ""]
    end

    test "a range picked with no times set spans from the first day's start to the last day's end", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?type=datetime&range&tz_static=Etc/UTC")

      view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()
      html = view |> element("[phx-click=select_date][value='2024-01-12']") |> render_click()

      assert hidden_value(html, "start_date") == "2024-01-10T00:00:00Z"
      assert hidden_value(html, "end_date") == "2024-01-12T23:59:59Z"
    end
  end

  describe "timezone as a string or nil" do
    test "a string timezone is applied without rendering the picker", %{conn: conn} do
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T22:00:00Z&tz_static=America/Denver")

      assert html =~ "03:00:00 PM"
      refute has_element?(view, "#test-date-picker-tz")
    end

    test "no timezone falls back to the preference without rendering the picker", %{conn: conn} do
      {:ok, view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T18:00:00Z&tz=America/New_York")

      assert html =~ "01:00:00 PM"
      refute has_element?(view, "#test-date-picker-tz")
    end

    test "a Date picker has no timezone to select, even given a field", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?start=2024-01-15&tz_field=America/Denver")

      refute has_element?(view, "#test-date-picker-tz")
    end
  end

  # Picks a timezone, as the combobox's hook does: it rewrites its hidden input and dispatches a
  # bubbling input event, so the caller's form change carries the new timezone.
  #
  # Pushed as an element change rather than through `form/3`, which refuses to set a hidden input to
  # a value it does not already render. The host LiveView keeps the fields it is not given, which is
  # what the browser would submit for them anyway.
  defp change_timezone(view, timezone) do
    view |> element("#picker-form") |> render_change(%{"test" => %{"timezone" => timezone}})
  end

  # What the browser sends on any change to the caller's form: every input, read back out of the
  # DOM. The picker's hidden inputs can be ahead of the caller's own state, and it is a change event
  # that flushes them - which is precisely what `change_timezone/2` on its own does not do.
  defp change_form(view, html, params) do
    dom = %{
      "start_date" => hidden_value(html, "start_date"),
      "end_date" => hidden_value(html, "end_date"),
      "timezone" => hidden_value(html, "timezone")
    }

    view |> element("#picker-form") |> render_change(%{"test" => Map.merge(dom, params)})
  end

  defp hidden_value(html, field) do
    html
    |> Floki.parse_fragment!()
    |> Floki.attribute("input[type=hidden][name='test[#{field}]']", "value")
    |> List.first()
  end

  # ── Clear-then-select regression (crash fix) ────────────────────────────────
  #
  # Selecting a start date moves editing to the end. Pressing Clear must move it
  # back to the start so the next date click is a new start-date pick rather
  # than an end-date pick against a nil start, which once crashed the LiveView.

  describe "clear then select in range mode" do
    test "selecting a date after clear does not crash and sets a new start date", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range")

      view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()
      assert render(view) =~ fmt(~D[2024-01-10])

      view |> element("[phx-click=clear]") |> render_click()
      refute render(view) =~ fmt(~D[2024-01-10])

      view |> element("[phx-click=select_date][value='2024-01-20']") |> render_click()
      assert render(view) =~ fmt(~D[2024-01-20])
    end

    test "the date picked after clear becomes the start, not the end", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range")

      view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()
      view |> element("[phx-click=clear]") |> render_click()
      view |> element("[phx-click=select_date][value='2024-01-20']") |> render_click()

      # Next click should be treated as end date (editing moves to the end after a start pick),
      # and both dates should form a valid range.
      view |> element("[phx-click=select_date][value='2024-01-25']") |> render_click()

      html = render(view)
      assert html =~ fmt(~D[2024-01-20])
      assert html =~ fmt(~D[2024-01-25])
      assert_range_marked(view, ~D[2024-01-20], ~D[2024-01-25])
    end
  end

  # ── CLDR calendar display ────────────────────────────────────────────────────
  #
  # Verifies that CLDR formatting survives the full LiveView render pipeline
  # (compare with render_component/2 unit tests in date_picker_test.exs).
  # The host LiveView mounts with current_date: ~D[2024-01-01] (January 2024).

  # ── Time format preference tests ─────────────────────────────────────────────
  #
  # The host LiveView accepts ?tf=24h to set the 24-hour time format preference.
  # Default (no ?tf param) uses 12-hour format.
  # Anchor: 2024-01-15T14:30:45Z = 14h UTC
  #   24h: hour input shows "14"
  #   12h: hour input shows "02" (2 PM)

  describe "time format preference" do
    test "24h preference displays afternoon hour in 24-hour notation", %{conn: conn} do
      {:ok, _view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T14:30:45Z&tf=24h")

      assert html =~ ~s(value="14")
      refute html =~ ~s(value="02")
    end

    test "default 12h preference converts afternoon hour to 12h notation", %{conn: conn} do
      {:ok, _view, html} =
        live(conn, "/test/date-picker?type=datetime&start=2024-01-15T14:30:45Z")

      assert html =~ ~s(value="02")
      refute html =~ ~s(value="14")
    end
  end

  describe "CLDR calendar display" do
    test "calendar header shows full month name and four-digit year", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker")

      assert html =~ "January 2024"
    end

    test "weekday column headers are CLDR abbreviated names", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker")

      assert html =~ "Sun"
      assert html =~ "Mon"
      assert html =~ "Sat"
    end

    test "day cells are zero-padded", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/test/date-picker")

      assert html =~ ~r/>\s*01\s*</
      assert html =~ ~r/>\s*31\s*</
    end
  end

  describe "state preservation across parent re-renders" do
    test "calendar month position is preserved when parent re-renders with unchanged values", %{conn: conn} do
      {:ok, view, html} = live(conn, "/test/date-picker")

      assert html =~ "January"

      # User navigates forward one month
      view |> element("[phx-click=next_month]") |> render_click()
      assert render(view) =~ "February"

      # Parent re-renders with the same form field values (same URL params)
      render_patch(view, "/test/date-picker")

      # Calendar should stay on February, not snap back to January
      assert render(view) =~ "February"
    end

    test "in-progress range selection is preserved when parent re-renders", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/test/date-picker?range")

      # User clicks a start date — moves editing to the end
      view |> element("[phx-click=select_date][value='2024-01-10']") |> render_click()
      assert render(view) =~ fmt(~D[2024-01-10])

      # Parent re-renders with the same form field values (nil for both)
      render_patch(view, "/test/date-picker?range")

      # The next date click should be treated as an END date selection,
      # not a start date reset (i.e., the editing state was preserved).
      view |> element("[phx-click=select_date][value='2024-01-20']") |> render_click()

      html = render(view)
      # Both dates must be set — if the editing state was reset, only the second date would appear
      assert html =~ fmt(~D[2024-01-10])
      assert html =~ fmt(~D[2024-01-20])
      assert_range_marked(view, ~D[2024-01-10], ~D[2024-01-20])
    end
  end
end
