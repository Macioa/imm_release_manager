# This file is responsible for configuring your umbrella
# and **all applications** and their dependencies with the
# help of the Config module.
#
# Note that all applications in your umbrella share the
# same configuration and dependencies, which is why they
# all use the same configuration file. If you want different
# configurations or dependencies per app, it is best to
# move said applications out of the umbrella.
import Config

# Components: run together with `mix phx.server`, or released alone with `mix release <name>`
config :imm_release_manager,
  components: [
    web: :shop_web,
    api1: :shop_api1,
    worker_a: :shop_worker_a,
    worker_b: :shop_worker_b,
    worker_db: :shop_worker_db,
    ui: :shop_ui,
    ledger_db: {:shop_ledger, db: []}
  ]

# Each app's packages: a component's release build compiles only the ones its code reaches
config :imm_dep_manager,
  packages: [
    shop: [
      {:dns_cluster, "~> 0.2.0"},
      {:phoenix_pubsub, "~> 2.4"},
      {:jason, "~> 1.4"},
      {:nimble_totp, "~> 1.0"},
      {:ecto_sql, "~> 3.13"},
      {:ecto_sqlite3, "~> 0.26"}
    ],
    shop_api1: [
      {:plug, "~> 1.16"},
      {:bandit, "~> 1.5"}
    ],
    shop_web: [
      {:phoenix, "~> 1.8.17"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:bandit, "~> 1.5"}
    ]
  ]

config :shop, ecto_repos: [Shop.Repo]

config :shop_web,
  generators: [context_app: :shop]

# Configures the endpoint
config :shop_web, ShopWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: ShopWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Shop.PubSub,
  live_view: [signing_salt: "zhVeZElJ"]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
