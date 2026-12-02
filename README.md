# ImmReleaseManager

Run every component of an app on one server, or build any component, or any set of
them, as its own release that holds only its own code and dependencies.

Components are queues, APIs, workers, UIs and so on. You declare each one once.
You never change code or configuration to switch between:

| Command | Result |
|---|---|
| `mix phx.server` / `mix run --no-halt` | Every component, in one VM |
| `mix release` | The full server release |
| `mix release -- api worker` | One release with only the api and worker code, and only their dependencies |
| `mix release worker` | Only the worker: its code, its dependencies, nothing else |
| `mix release --each` | One release per component |
| `ACTIVE_COMPONENTS=worker bin/my_app start` | A full release that runs only the worker, without a rebuild |

A simple client/server app can grow into dedicated components that run anywhere.
A worker can run on the server today and as a minimal cloud job tomorrow, from the
same code.

## Everything the app declares

**mix.exs**: the dependency and one alias.

```elixir
def project do
  [app: :my_app, version: "0.1.0", elixir: "~> 1.18", deps: deps(), aliases: [release: "imm.release"]]
end

defp deps, do: [{:imm_release_manager, github: "Macioa/imm_release_manager"}]
```

Without the alias, run `mix imm.release` instead of `mix release`.

**config/config.exs**: the components. Each one lists the packages that only it uses.
Don't add those packages to `mix.exs`.

```elixir
config :imm_release_manager,
  components: [
    core: [children: [MyApp.Repo], deps: [{:ecto_sql, "~> 3.12"}, {:postgrex, ">= 0.0.0"}]],
    api: [http: [plug: MyApp.Router], deps: [{:plug, "~> 1.16"}], paths: ["lib/my_app/api"], requires: [:core]],
    worker: [children: [MyApp.Worker], paths: ["lib/my_app/worker"], requires: [:core]]
  ]
```

**config/runtime.exs**: read a component's settings only where it runs.

```elixir
if config_env() == :prod and ImmReleaseManager.active?(:api) do
  config :my_app, api_token: System.fetch_env!("API_TOKEN")
end
```

That is all. The app needs no Application module and no `releases:` list. It needs
no Bandit child, no `mod:` and no Burrito steps. The library starts the active
components itself.

## Component options

| Key | Meaning |
|---|---|
| `children` | Child specs, started under the component's own supervisor |
| `http` | `[plug: MyRouter, port: 4000, port_env: "PORT"]`, served by Bandit (added for you) |
| `deps` | Mix dependencies this component uses. Components may repeat shared ones |
| `paths` | Source paths that belong to the component. They are left out of builds without it |
| `requires` | Other components it needs. They are built and started with it |
| `default` | Started in full server mode. Default `true` |
| `burrito` | Burrito options for this component's binary. Overrides `config :imm_release_manager, burrito:` |

Code in no component's `paths` is shared and is in every build.

## Which components run

1. `ACTIVE_COMPONENTS=api,worker`
2. The release: `bin/worker` runs the worker, `bin/api__worker` runs both
3. Every `default: true` component

A component always brings what it `requires`. A release only runs what was built
into it. If you ask a worker release for `api`, it logs a warning and skips it.

## Standalone binaries (Burrito)

```elixir
config :imm_release_manager, burrito: [targets: [linux: [os: :linux, cpu: :x86_64]]]
```

`burrito` is then fetched for you, and every release gets the `Burrito.wrap/1` step.
Burrito needs `zig` and `xz` on the build machine.

## More

- [How it works](docs/how_it_works.md)
- [Testing](docs/testing.md)
- [Example app](examples/demo)
- [For LLMs](llms.txt)
