defmodule DemoWeb.DemoLive do
  @moduledoc false
  use DemoWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    next_style = Stream.cycle([:daisyui, :tailwind])

    {
      :ok,
      socket
      |> assign(form: to_form(%{"datetime" => DateTime.now!("Etc/UTC")}))
      |> assign(:next_style, Stream.drop(next_style, 1))
      |> assign(:style, next_style |> Enum.take(1) |> List.first())
      # Users of the calendar should provide form values as Etc/UTC. For display
      # purposes, form input datetime values are shifted to the timezone provided
      # to the LiveCalendar component. Therefore, if timezone America/New_York was
      # provided to the component, the following example represents the time it is
      # now in that timezone and not in Warsaw, Poland.
    }
  end

  @impl true
  def handle_event("update-date", params, socket) do
    date =
      case params["date"] do
        date when date in ["", nil] -> nil
        date -> Date.from_iso8601!(date)
      end

    datetime =
      case params["datetime"] do
        datetime when datetime in ["", nil] -> nil
        datetime -> datetime |> NaiveDateTime.from_iso8601!() |> DateTime.from_naive!("Etc/UTC")
      end

    {:noreply, assign(socket, form: to_form(%{"date" => date, "datetime" => datetime}))}
  end

  def handle_event("set-preset-date", _params, socket) do
    {:noreply, update(socket, :form, &(&1.source |> Map.put("date", Date.utc_today()) |> to_form()))}
  end

  @impl true
  def handle_event("change-style", _params, socket) do
    {:noreply,
     socket
     |> assign(:next_style, Stream.drop(socket.assigns.next_style, 1))
     |> assign(:style, socket.assigns.next_style |> Enum.take(1) |> List.first())}
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
