defmodule LiveDatePicker.MixProject do
  use Mix.Project

  def project do
    [
      app: :live_date_picker,
      version: "0.2.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      dialyzer: [
        list_unused_filters: true,
        flags: [:no_opaque],
        plt_file: {:no_warn, "priv/plts/project.plt"},
        plt_add_apps: [:mix, :credo]
      ],
      aliases: aliases(),
      package: package(),
      deps: deps(),
      docs: docs(),
      name: "LiveDatePicker",
      source_url: "htts://github.com/thoroai/live_date_picker",
      homepage_url: "https://github.com/thoroai/live_date_picker",
      description: """
      Phoenix LiveComponent for form date, time, and datetime inputs.
      """
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:phoenix, "~> 1.8.3"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:phoenix_live_view, "~> 1.1.0"},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:floki, ">= 0.30.0", only: :test},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.4", runtime: false},
      # shortcut: tracks the unmerged catch-up branch, pin the v0.2.0 tag once thoroai/ex_floating_ui#1 merges.
      {:ex_floating_ui, github: "thoroai/ex_floating_ui", branch: "acherry/catch-up-from-portal"},
      {:localize, "~> 0.50"},
      {:tz_extra, "~> 0.45"},

      # Style & Linting
      {:ex_check, "~> 0.14.0", only: :dev, runtime: false},
      {:credo, ">= 0.0.0", only: [:dev], runtime: false},
      {:styler, "~> 1.10", only: [:dev, :test], runtime: false},
      {:canonical_tailwind, "~> 0.3.5", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:doctor, ">= 0.0.0", only: [:dev], runtime: false},
      {:gettext, ">= 0.0.0"},
      {:sobelow, ">= 0.0.0", only: [:dev], runtime: false},
      {:mix_audit, ">= 0.0.0", only: [:dev], runtime: false}
    ]
  end

  defp package do
    [
      links: %{
        "GitHub" => "https://github.com/thoroai/live_date_picker"
      },
      files: files()
    ]
  end

  defp files do
    ~w"""
    priv
    lib
    assets/css
    mix.exs
    package.json
    """
  end

  defp docs do
    []
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "assets.setup", "assets.build"],
      "setup.project": ["setup", "cmd --cd demo mix setup"],
      demo: &demo/1,
      "assets.setup": ["esbuild.install --if-missing"],
      "assets.build": [
        "compile",
        "esbuild module",
        "esbuild cdn",
        "esbuild cdn_min",
        "esbuild main"
      ],
      precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"]
    ]
  end

  # `mix cmd` starts its program in a new session, so the terminal's Ctrl-C never reaches the demo server. The server is
  # stopped instead when this VM exits and closes the program's stdin.
  defp demo(_args) do
    Mix.Task.run("cmd", [
      "--cd",
      "demo",
      "sh",
      "-c",
      """
      exec 3<&0
      mix deps.get || exit
      mix phx.server 3<&- &
      server=$!
      { cat <&3; kill $server; } >/dev/null 2>&1 &
      wait $server
      """
    ])
  end
end
