# How it works

One declaration, `config :imm_release_manager, components:`, drives three things.

## 1. Dependencies (imm_dep_manager)

Mix loads the app's config before it evaluates `imm_dep_manager`'s `mix.exs`. That
file declares each component's `deps`, plus `bandit` for `http` components and
`burrito` when configured. It declares them all with `runtime: false`, so no
package is started or released unless a component needs it.

`IMM_RELEASE_COMPONENTS=worker,core` limits the declared packages to those
components. Queues with a `component:` key are limited the same way. When the
variable is unset, every component's packages are declared, as before.

## 2. Runtime

`ImmReleaseManager.Application` runs first:

1. It picks the active components: `ACTIVE_COMPONENTS`, then the release name,
   then the defaults. Each one brings what it `requires`.
2. It starts those components' dependency applications.
3. It starts one supervisor per component, holding its `children` and its Bandit
   `http` child.

## 3. Builds (`mix release` → `mix imm.release`)

For `mix release worker`:

1. The task expands `worker` with what it requires and names the release
   (`worker`, `api__worker`).
2. It starts a new Mix process with these settings:
   - `MIX_ENV=prod`, unless MIX_ENV is set
   - `IMM_RELEASE_COMPONENTS`
   - `MIX_BUILD_PATH=_build/prod-worker`
   A new process is needed because dependencies are resolved when Mix starts.
3. In that process, `mix imm.release.assemble`:
   - sets `elixirc_paths` to the app's paths without the `paths` of the components
     that are left out
   - sets the release: the selected components' packages loaded, and
     `[:assemble]` steps (plus `Burrito.wrap/1`)
   - compiles, then checks the compiled modules. If any of them calls a module
     missing from this build, the build fails with the list.
   - runs Mix's own `release` task

The other components' packages are never fetched into this build, never compiled
and never released. Their code is never compiled either. `_build/prod` stays the
full server's.

## Limits

- `imm_release_manager` sets those Mix settings with `Mix.ProjectStack.merge_config/1`.
  That function is not documented, so it may change with a new Elixir version. The
  integration tests cover it.
- Shared code, meaning code in no component's `paths`, is in every build. If it
  uses a component's package, the check fails that build. Move it into the
  component's `paths`.
- `mix.exs` options that name a component's package (for example
  `listeners: [Phoenix.CodeReloader]`) must not apply to builds without it. Keep them
  under `if Mix.env() == :dev`.
- Release names use `__` between components, so component names must not contain `__`.
