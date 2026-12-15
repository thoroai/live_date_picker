defmodule DemoWeb.ExamplesLive do
  @moduledoc """
  The Dates, Times & timezones and Typing pages: sections of example pickers, each with its values and code.
  """
  use DemoWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {title, intro, sections, values} = page(socket.assigns.live_action)

    {:ok,
     assign(socket,
       page_title: title,
       title: title,
       intro: intro,
       sections: sections,
       examples: Enum.flat_map(sections, & &1.examples),
       values: values
     )}
  end

  @impl true
  def handle_event("change", %{"ex" => params}, socket) do
    settings = Enum.map(socket.assigns.examples, & &1.settings)
    {:noreply, update(socket, :values, &cast(&1, params, settings))}
  end

  def handle_event("change", _params, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current={@live_action}>
      <.page_header title={@title}>{@intro}</.page_header>
      <.form :let={form} for={to_form(@values, as: :ex)} id="examples-form" phx-change="change">
        <section :for={section <- @sections} class="mb-12">
          <h2 class="text-xl font-semibold">{section.title}</h2>
          <p class="mt-1 text-sm text-base-content/70">{section.intro}</p>
          <div class={[
            "mt-5 grid grid-cols-1 gap-5",
            not Map.get(section, :wide, false) && "xl:grid-cols-2"
          ]}>
            <.picker_example
              :for={example <- section.examples}
              title={example.title}
              note={example.note}
              settings={example.settings}
              form={form}
            />
          </div>
        </section>
      </.form>
    </Layouts.app>
    """
  end

  defp page(:dates) do
    today = Date.utc_today()

    sections = [
      %{
        title: "Single dates and ranges",
        intro: "Type the date in the shown format, or pick it from the calendar.",
        examples: [
          %{title: "Date", note: "A single date.", settings: %{id: :date, type: Date}},
          %{
            title: "Range",
            note: "The first click sets the start, the second the end. Hover to preview the range.",
            settings: %{id: :range_start, end: :range_end, type: Date}
          },
          %{
            title: "Open ends",
            note: "Clear either end with × to leave it open, such as everything since a date.",
            settings: %{id: :open_start, end: :open_end, type: Date}
          }
        ]
      },
      %{
        title: "Limits and labels",
        intro: "Keep the user inside a window, and choose what the empty picker says and shows.",
        examples: [
          %{
            title: "Limits",
            note: "Only the 10 days either side of today can be picked. Months outside the window are disabled.",
            settings: %{
              id: :limits_start,
              end: :limits_end,
              type: Date,
              min: Date.add(today, -10),
              max: Date.add(today, 10)
            }
          },
          %{
            title: "Placeholders and starting month",
            note: "The calendar opens on January next year, and Go to Today returns there.",
            settings: %{
              id: :labels_start,
              end: :labels_end,
              type: Date,
              date_placeholder: "Arrival",
              end_date_placeholder: "Departure",
              current_date: Date.new!(today.year + 1, 1, 1)
            }
          }
        ]
      }
    ]

    values = %{"open_start" => Date.add(today, -30)}

    {"Dates", "Pick a date or a date range. The form receives plain Date values.", sections, values}
  end

  defp page(:times) do
    today = Date.utc_today()
    now = DateTime.truncate(DateTime.utc_now(), :second)

    sections = [
      %{
        title: "Datetimes",
        intro: "The time panel sets the hour, minute and second, with quick times for the start and end of the day.",
        wide: true,
        examples: [
          %{title: "Datetime", note: "A single datetime.", settings: %{id: :datetime, type: DateTime}},
          %{
            title: "Range",
            note: "The last 7 days, set by the page on load.",
            settings: %{id: :range_start, end: :range_end, type: DateTime}
          },
          %{
            title: "Without seconds",
            note: "Seconds are hidden. An end still runs to :59, so its last minute is included.",
            settings: %{id: :minutes_start, end: :minutes_end, type: DateTime, seconds: false}
          },
          %{
            title: "24-hour clock",
            note: "The time pattern decides the clock. HH counts 00 to 23.",
            settings: %{id: :clock_start, end: :clock_end, type: DateTime, time_format: "HH:mm:ss"}
          },
          %{
            title: "Limits",
            note: "From 14 days ago at 08:00 UTC up to now. Times past a limit snap to it.",
            settings: %{
              id: :limits_start,
              end: :limits_end,
              type: DateTime,
              min: DateTime.new!(Date.add(today, -14), ~T[08:00:00]),
              max: now
            }
          }
        ]
      },
      %{
        title: "Timezones",
        intro: "Times are picked in a timezone and handed to the form in UTC.",
        wide: true,
        examples: [
          %{
            title: "Timezone picker",
            note: "Change the timezone with the globe. The wall clock stays and the UTC value shifts.",
            settings: %{id: :tz_start, end: :tz_end, type: DateTime, tz: :tz}
          },
          %{
            title: "Fixed timezone",
            note: "Always New York, with no picker.",
            settings: %{id: :ny_start, end: :ny_end, type: DateTime, static_tz: "America/New_York"}
          },
          %{
            title: "Timezone in the format",
            note: "The zone is shown in the input but not typed.",
            settings: %{
              id: :zone_start,
              end: :zone_end,
              type: DateTime,
              tz: :zone_tz,
              date_format: "MMM d, y",
              time_format: "h:mm a zzzz",
              seconds: false
            }
          }
        ]
      }
    ]

    values = %{
      "range_start" => DateTime.shift(now, week: -1),
      "range_end" => now,
      "tz" => "Europe/Paris",
      "tz_start" => DateTime.shift(now, day: -1),
      "tz_end" => now,
      "zone_tz" => "Asia/Tokyo",
      "zone_start" => DateTime.shift(now, day: -1),
      "zone_end" => now
    }

    {"Times & timezones", "Pick a datetime or a datetime range. The form receives DateTime values in UTC.", sections,
     values}
  end

  defp page(:typing) do
    sections = [
      %{
        title: "The mask",
        intro:
          "Type a value in the input's pattern. The mask fills in separators and names as you go; Enter or Tab commits.",
        examples: [
          %{
            title: "Digits only",
            note: ~s(Type "08122026 1730". The dots, the space and the colon are filled in.),
            settings: %{id: :digits, type: DateTime, date_format: "dd.MM.y", time_format: "HH:mm", seconds: false}
          },
          %{
            title: "Month and weekday names",
            note: ~s(Type "dec 8 2026 5 30 p". Names complete from their first letters; the weekday fills itself in.),
            settings: %{id: :names, type: DateTime, date_format: "EEEE, MMMM d, y", time_format: "h:mm a", seconds: false}
          },
          %{
            title: "Afternoon hours on a 12-hour clock",
            note: ~s(Type "12/08/2026 15:30:00". 15 becomes 03 and PM is filled in.),
            settings: %{id: :afternoon, type: DateTime}
          },
          %{
            title: "Words in the pattern",
            note: ~s(Literal text, such as 年 or "de", is filled in after each field. Type "2026 12 8 15 30".),
            settings: %{id: :words, type: DateTime, date_format: "y年M月d日", time_format: "H:mm", seconds: false}
          }
        ]
      },
      %{
        title: "Invalid text",
        intro: "Text that is not a date stays in the input with an error, and the form is told the field is invalid.",
        examples: [
          %{
            title: "A day that does not exist",
            note:
              ~s(Type "02/30/2026" and press Enter. The form receives "invalid" instead of the text; Escape restores the last value.),
            settings: %{id: :invalid, type: Date, errors: true}
          },
          %{
            title: "Outside the limits",
            note: ~s(Only 2026 can be picked. Type a date in 2027 to see the error.),
            settings: %{id: :outside, type: Date, min: ~D[2026-01-01], max: ~D[2026-12-31], errors: true}
          }
        ]
      }
    ]

    {"Typing", "Every picker takes typed input in its CLDR pattern, with a mask that keeps the text valid as you type.",
     sections, %{}}
  end
end
