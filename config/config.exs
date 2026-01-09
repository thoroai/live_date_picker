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

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  module: esbuild.(~w(--format=esm --sourcemap --outfile=../priv/static/live_date_picker.esm.js)),
  main: esbuild.(~w(--format=cjs --sourcemap --outfile=../priv/static/live_date_picker.cjs.js)),
  cdn:
    esbuild.(~w(--format=iife --target=es2022 --global-name=ExFloatingUI --outfile=../priv/static/live_date_picker.js)),
  cdn_min:
    esbuild.(
      ~w(--format=iife --target=es2022 --global-name=ExFloatingUI --minify --outfile=../priv/static/live_date_picker.min.js)
    )

config :live_date_picker,
  generators: [timestamp_type: :utc_datetime]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  live_date_picker: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]
