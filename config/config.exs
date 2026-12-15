# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

esbuild = fn args ->
  [
    args: ~w(./js/live_date_picker --bundle) ++ args,
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]
end

# The application owns these when the picker is a dependency. Here they serve the library's own tests.
config :elixir, :time_zone_database, Tz.TimeZoneDatabase

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  module: esbuild.(~w(--format=esm --sourcemap --outfile=../priv/static/live_date_picker.esm.js)),
  main: esbuild.(~w(--format=cjs --sourcemap --outfile=../priv/static/live_date_picker.cjs.js)),
  cdn:
    esbuild.(~w(--format=iife --target=es2022 --global-name=LiveDatePicker --outfile=../priv/static/live_date_picker.js)),
  cdn_min:
    esbuild.(
      ~w(--format=iife --target=es2022 --global-name=LiveDatePicker --minify --outfile=../priv/static/live_date_picker.min.js)
    )

config :live_date_picker,
  generators: [timestamp_type: :utc_datetime]

config :localize,
  otp_app: :live_date_picker,
  supported_locales: [:en, :es, :fr, :de, :it, :th],
  allow_runtime_locale_download: true

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

config :phoenix, :json_library, JSON

# Only for canonical_tailwind in `mix format`: the demo's CSS knows Tailwind and the library's tokens.
config :tailwind,
  version: "4.2.2",
  live_date_picker: [args: ~w(--input=assets/css/app.css), cd: Path.expand("../demo", __DIR__)]

if config_env() == :test do
  config :live_date_picker, LiveDatePicker.TestEndpoint,
    secret_key_base: String.duplicate("live_date_picker", 4),
    live_view: [signing_salt: "live_date_picker"],
    server: false

  config :logger, level: :warning
end
