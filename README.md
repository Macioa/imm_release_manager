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

There is no component declaration. Add this to the umbrella's root `mix.exs`:

```elixir
defp deps, do: [{:imm_release_manager, github: "Macioa/imm_release_manager"}]
defp aliases, do: [release: "imm.release"]
```

The library works out the rest:

| What | How |
|---|---|
| The components | Every umbrella app that no other umbrella app depends on |
| The shared code | The umbrella apps the components depend on (`in_umbrella: true`) |
| Names | `my_app_api1` can be called `api1`, because every app shares the `my_app_` prefix |
| A component's code | All of its own modules |
| Shared code to keep | Every shared module the component's code reaches, through every level, plus protocol implementations for kept structs |
| Packages to keep | Packages that kept code reaches. Optional dependencies only count when kept code names them |
| What to start | Each component's own Application, as usual |

Components, packages and children are never listed anywhere a second time.

## Tree shaking

`api1` and `web` both use `Shop.Format` from the shared app `shop`. Only `api1` uses
`Shop.Pricing` and its `jason`. Only `worker_a` uses `Shop.Reports` and its
`nimble_totp`. Nobody uses `Shop.Unused`.

```text
mix release api1      shop: Application, Format, Pricing        + jason, bandit, plug
mix release web       shop: Application, Format, Inventory      + phoenix
mix release worker_a  shop: Application, Reports                + nimble_totp
mix release worker_b  no shop at all                            (9.6 MB lib/)
mix release           everything                                (27 MB lib/)
```

The build prints what it dropped:

```text
imm.release: shaken out 4 shared modules [Shop, Shop.Pricing, Shop.Reports, Shop.Unused]
imm.release: shaken out 1 packages [:nimble_totp]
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

## More

- [How it works](docs/how_it_works.md)
- [Testing](docs/testing.md)
- [Example umbrella](examples/umbrella)
- [For LLMs](llms.txt)
