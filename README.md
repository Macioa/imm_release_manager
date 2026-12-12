# ImmReleaseManager

Run every component of an umbrella app on one server, or pop any component off into
its own release. That release holds only the code and the packages the component
actually uses.

Components are APIs, workers, queues, UIs and so on. Each one is an app in the
umbrella. Code they share lives in shared apps, the way `mix phx.new --umbrella` puts
it in `apps/my_app`. Nothing has to change to move between:

| Command | Result |
|---|---|
| `mix phx.server` / `mix run --no-halt` | Every component, in one VM |
| `mix release` | The `server` release: every component |
| `mix release api1` | Only api1, with only the shared code and packages api1 uses |
| `mix release -- api1 worker_a` | One release with both (`api1__worker_a`) |
| `mix release --each` | One release per component |
| `ACTIVE_COMPONENTS=worker_a bin/server start` | The server release, running only worker_a |

A simple client/server app grows into dedicated components that run anywhere. A
worker runs on the server today and as a minimal cloud job tomorrow, from the same code.

## Declaration

Add this to the umbrella's root `mix.exs`:

```elixir
defp deps, do: [{:imm_release_manager, github: "Macioa/imm_release_manager", tag: "v0.0.2"}]
defp aliases, do: [release: "imm.release"]
```

Then name the components in `config/config.exs`, one line each:

```elixir
config :imm_release_manager,
  components: [
    products: :market_web,
    orders: :market_orders,
    scraper: :market_scraper,
    tokens: :market_tokens,
    pipeline: :market_pipeline
  ]
```

`mix release products`, `mix release -- scraper tokens` and `ACTIVE_COMPONENTS=pipeline`
use these names. The list is optional. Without it, every umbrella app no other one
depends on is a component, named without the prefix all apps share (`market_orders` is
`orders`).

A database is an umbrella app holding a repo, declared with what it can do:

```elixir
    auth_db: {:market_auth_db, db: []},
    events_db: {:market_events_db, db: [:time_series]},
    vec_db: {:market_vec_db, db: [:vector]}
```

It is a component like the others. `ImmReleaseManager.dbs()` lists them as `{name, app, aspects}`, and
`ImmReleaseManager.dbs(:vector)` only those with that aspect.

A mobile app (React Native, not an umbrella app) is listed with the components too:

```elixir
    mobile: {:market_mobile, mobile: [:android, :ios]}
```

It is no mix component: `mix phx.server` and `mix release` leave it out, and naming it
(`mix release -- web mobile`) is an error. It is compiled for Android or iOS on its own.
`ImmReleaseManager.Umbrella.mobiles()` lists them as `{name, app, targets}`.

The library works out the rest:

| What | How |
|---|---|
| The components | The declared ones, or every umbrella app that no other umbrella app depends on |
| The shared code | The umbrella apps the components depend on (`in_umbrella: true`) |
| Names | `my_app_api1` can be called `api1`, because every app shares the `my_app_` prefix |
| A component's code | All of its own modules |
| Shared code to keep | Every shared module the component's code reaches, through every level, plus protocol implementations for kept structs |
| Packages to keep | Packages kept code names, and what they require. A package's optional integrations (Plug naming Phoenix) only count when an umbrella app in the build declares that package |
| What to start | Each component's own Application, as usual. A shared app's Application starts only the children kept code names: the Repo for a worker that queries, `Shop.PubSub` for the web |

A component is one line. Its code, packages and processes are never listed.

## Compile only what a component uses (imm_dep_manager)

With [imm_dep_manager](https://github.com/Macioa/imm_dep_manager), a component's release
build also compiles only the packages and shared code it reaches. The app lists its packages
once, in `config/config.exs`, and each umbrella app depends on imm_dep_manager instead:

```elixir
# config/config.exs
config :imm_dep_manager,
  packages: [
    {:phoenix, "~> 1.8"},
    {:ecto_sql, "~> 3.13"},
    {:pbkdf2_elixir, "~> 3.0"}
  ]

# apps/<app>/mix.exs (umbrella deps and test/dev tools stay here)
defp deps, do: [{:my_app, in_umbrella: true}, {:imm_dep_manager, github: "Macioa/imm_dep_manager"}]
```

Development and the full server get every package. `mix release <component>` then:

1. plans in the full build (`_build/prod`): the shared files and the packages the
   component's code reaches, plus what those files need to compile
2. compiles in its own workspace (`_build/imm/<component>`) holding only those files, with
   `IMM_DEP_PACKAGES` so imm_dep_manager declares only those packages: the others are never
   fetched or compiled
3. shakes and releases it to `_build/prod-<component>/rel/<component>`

On an Immutable Stack project (init, add_api, add_auth), the billing API compiles 38 of the
full build's 67 apps, and none of auth's packages.

## (Technically not) Tree Shaking

The shared app `shop` is the core `mix phx.new --umbrella` makes. Its Application starts
a Repo (Ecto, SQLite), Phoenix.PubSub and DNSCluster. `api1` and `web` both use
`Shop.Format`. Only `api1` uses `Shop.Pricing` and its `jason`. Only `worker_a` uses
`Shop.Reports` and its `nimble_totp`. Only `worker_db` uses `Shop.Repo`. Nobody uses
`Shop.Unused`.

```text
release    shared code kept                     core children started   packages beyond the runtime                   lib/
api1       Format, Pricing                      none                    bandit, plug, jason                           25 MB
web        Format, Inventory (+ its impl)       Shop.PubSub             phoenix, phoenix_pubsub, bandit, plug, jason  27 MB
worker_a   Reports                              none                    nimble_totp                                   20 MB
worker_db  Repo, Orders, Order                  Shop.Repo               ecto, ecto_sql, ecto_sqlite3, exqlite         24 MB
worker_b   no shared app                        -                       none                                          9.6 MB
server     everything                           all                     everything                                    31 MB
```

The build prints what it dropped:

```text
imm.release: shaken out 7 shared modules [Shop, Shop.Format, Shop.Inventory, ...]
imm.release: shaken out 17 packages [:bandit, :dns_cluster, :phoenix, :phoenix_pubsub, ...]
imm.release: shaken out shared Application children [DNSCluster, Phoenix.PubSub]
```

## Settings only one component needs

`config/runtime.exs` is shared, so guard the settings of each component with
`ImmReleaseManager.active?/1`. A worker then boots without the web's `SECRET_KEY_BASE`:

```elixir
if config_env() == :prod and ImmReleaseManager.active?(:web) do
  # SECRET_KEY_BASE, PORT, ...
end
```

## Standalone binaries (Burrito)

Add `{:burrito, "~> 1.6", runtime: false}` to the root `mix.exs` and:

```elixir
config :imm_release_manager, burrito: [targets: [linux: [os: :linux, cpu: :x86_64]]]
```

Every release is then wrapped by Burrito. Burrito needs `zig` and `xz` on the build machine.

## Queues: ownership and `process_on` (imm_queue)

`ImmReleaseManager.Queues.ownership(apps \\ Umbrella.apps(), releases \\ nil, ids \\ <queues_and_streams ids>)`
answers which releases include each channel's app (`<prefix>_<id>_queue`, `_pubsub` or `_logstream`):

```elixir
%{"orders" => %{app: :shop_orders_queue, owner: "queue", publishers: ["web", "queue", "worker"]}}
```

`releases` is `[{name, [component app]}]`; by default each component is its own release. Every
release that includes the app may publish. The owner (which creates the cloud queue) is the release
whose component is the app itself, else the first release that includes it. From the shell:

```bash
mix imm.release.queues                                  # each component alone
mix imm.release.queues web=web,orders_queue worker=order_worker
# {"orders":{"app":"shop_orders_queue","owner":"web","publishers":["web","worker"]}}
```

`config :imm_queue, process_on: [orders: :lambda]` moves a channel's consumers to a function. imm_queue
skips them at boot; a component build also drops a shared app's children whose module is one of that
channel's workers (`Queues.function_workers/2`, `Children.drop/2`).

## More

- [How it works](docs/how_it_works.md)
- [Testing](docs/testing.md)
- [Example umbrella](examples/umbrella)
- [For LLMs](llms.txt)
