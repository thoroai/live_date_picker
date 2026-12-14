defmodule DemoWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use DemoWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @pages [
    {:playground, "/", "Playground", "hero-sparkles"},
    {:dates, "/dates", "Dates", "hero-calendar-days"},
    {:times, "/times", "Times & timezones", "hero-clock"},
    {:typing, "/typing", "Typing", "hero-pencil-square"},
    {:forms, "/forms", "Forms", "hero-document-check"}
  ]

  @doc """
  Renders a page inside the header and the page navigation.

  ## Arguments

    * `current` - the page being shown, which the navigation marks.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :current, :atom, required: true
  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :pages, @pages)

    ~H"""
    <header class="navbar border-b border-base-300 px-4 sm:px-6 lg:px-8">
      <div class="flex-1">
        <a href="/" class="flex w-fit items-center gap-2">
          <.icon name="hero-calendar-days" class="size-6 text-primary" />
          <span class="font-semibold">LiveDatePicker</span>
          <span class="text-xs text-base-content/50">
            v{Application.spec(:live_date_picker, :vsn)}
          </span>
        </a>
      </div>
      <div class="flex-none">
        <ul class="flex items-center gap-4 px-1">
          <li>
            <a href="https://github.com/thoroai/live_date_picker" class="btn btn-ghost btn-sm">
              GitHub
            </a>
          </li>
          <li>
            <.theme_toggle />
          </li>
        </ul>
      </div>
    </header>

    <div role="tablist" class="tabs-border tabs overflow-x-auto px-2 lg:hidden">
      <.link
        :for={{key, path, label, _icon} <- @pages}
        navigate={path}
        role="tab"
        class={["tab shrink-0", key == @current && "tab-active"]}
      >
        {label}
      </.link>
    </div>

    <div class="mx-auto flex max-w-7xl gap-8 px-4 py-10 sm:px-6 lg:px-8">
      <ul class="menu sticky top-6 hidden h-fit w-56 shrink-0 rounded-box bg-base-200 lg:flex">
        <li :for={{key, path, label, icon} <- @pages}>
          <.link navigate={path} class={key == @current && "menu-active"}>
            <.icon name={icon} class="size-4" /> {label}
          </.link>
        </li>
      </ul>
      <main class="min-w-0 flex-1">{render_slot(@inner_block)}</main>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center rounded-full border-2 border-base-300 bg-base-300">
      <div class="absolute left-0 h-full w-1/3 rounded-full border border-base-200 bg-base-100 brightness-200 transition-[left] in-data-[theme=dark]:left-2/3 in-data-[theme=light]:left-1/3" />

      <button
        class="flex w-1/3 cursor-pointer p-2"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex w-1/3 cursor-pointer p-2"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex w-1/3 cursor-pointer p-2"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
