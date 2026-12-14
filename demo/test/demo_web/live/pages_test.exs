defmodule DemoWeb.PagesTest do
  use DemoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "every page renders its pickers", %{conn: conn} do
    for {path, heading} <- [
          {"/", "Any pattern, any locale"},
          {"/dates", "Dates"},
          {"/times", "Times &amp; timezones"},
          {"/typing", "Typing"},
          {"/forms", "Forms"}
        ] do
      {:ok, _view, html} = live(conn, path)
      assert html =~ heading
      assert html =~ ~s(phx-hook="Calendar")
    end
  end

  test "the playground applies a preset's pattern and locale", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    html = view |> element("button", "Japanese") |> render_click()

    assert html =~ ~s(value="y年M月d日")
    assert html =~ ~s(id="start-ja-datetime")
  end

  test "the playground switches between a single picker and a range", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    html = view |> form("#settings-form", settings: %{range: "false"}) |> render_change()
    refute html =~ ~s(id="playground-form_end-input")

    html = view |> form("#settings-form", settings: %{range: "true"}) |> render_change()
    assert html =~ ~s(id="playground-form_end-input")
  end

  test "the playground explains a pattern it cannot use", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    html = view |> form("#settings-form", settings: %{date_format: "MM/yyyy"}) |> render_change()

    assert html =~ "Missing day"
  end

  test "the forms page shows the server's error on the picker", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/forms")

    html =
      view
      |> element("#checked-form")
      |> render_change(%{week: %{week_start: "2026-12-01", week_end: "2026-12-20"}})

    assert html =~ "must be within a week of the start"
  end
end
