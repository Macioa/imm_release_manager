# How it works

## Server

Mix starts every umbrella app, so `mix phx.server` runs every component. Each one is
started by its own Application, as in any umbrella.

## A component release (`mix release api1`)

1. `mix imm.release` reads the umbrella:
   - The components are the apps nothing depends on.
   - The shared apps are the ones the selected components depend on.
2. It starts a new Mix process for the build, with these settings:
   - `MIX_ENV=prod`, unless MIX_ENV is set
   - its own build directory, `_build/prod-api1`. Tree shaking deletes code from it,
     so the server's `_build/prod` is never touched
   - Mix listeners off. `Phoenix.CodeReloader` is for development.
3. That process compiles. It then indexes every compiled module of the components, the
   shared apps and the packages. A module's references are every atom in its debug
   info, literals included: aliases, `plug MyRouter`, route tuples.
4. Tree shaking (`ImmReleaseManager.Shake`) starts from the component's apps and repeats
   until nothing changes:
   - a component's modules are kept, and so are all modules of an included package
     (except protocol implementations for structs nothing keeps)
   - a shared app keeps its Application module, the modules kept code names, and
     protocol implementations for its kept structs
   - a package is included when umbrella code names one of its modules, or when an
     included package requires it. When package code names another package, that's an
     optional integration (Plug naming Phoenix). It only counts when an umbrella app in the
     build declares that package, the way a core app declares the `postgrex` that
     `ecto_sql` uses.
   - Mix tasks name nothing: they are development tooling
   - a shared app's Application module names nothing itself. Its children are evaluated
     at build time by running a copy of its `start/2` that returns them. A child is kept
     when kept code or the component's config names a module in its spec (`Shop.Repo`, or
     `Shop.PubSub` in `{Phoenix.PubSub, name: Shop.PubSub}`). Kept children are shaken
     in turn, until nothing changes.
5. The build directory is pruned:
   - dropped shared modules are deleted
   - each shared app's Application module is recompiled from its debug info, so its
     `Supervisor.start_link(children, opts)` starts only the kept children
   - each shared app's .app lists only its kept modules and packages
   - packages nobody reached are deleted
6. The release is defined and built:
   - the components are loaded
   - `imm_release_manager` starts them at boot
   - a file in the release records which components it holds

## A release at boot

`ImmReleaseManager.Application` reads which components the release holds. It starts
all of them, or only those in `ACTIVE_COMPONENTS`. A name the release does not hold is
skipped with a warning.

## Limits

- **`config/runtime.exs` runs in every release**, so shared modules it calls
  (`MyApp.Keys.pull(...)`) are kept. Modules it only mentions (`config :my_app, MyApp.Repo, ...`)
  don't count. Guard settings for code a release may not hold with `Code.ensure_loaded?/1`:
  `if Code.ensure_loaded?(MyApp.Repo), do: ...` reads `DATABASE_URL` only in releases with the Repo.
- **Clustering processes nothing names are dropped from component releases**, such as
  `Cluster.Supervisor` (libcluster) or DNSCluster. Start them from a component that should cluster.
- **Code reached only by name at runtime is invisible to the index.** For example,
  `apply(String.to_atom("Elixir.Shop.X"), ...)`, or a module named only in a config file
  of another app. A component's own config is read, so modules named there are kept.
- **A shared Application child that nothing names is dropped from component releases.**
  For example, a background process that only the core uses, or DNSCluster. The server
  release starts everything as usual. Start a process from the component that needs it
  to keep it in that component's release.
- **Children are read when a shared Application calls `Supervisor.start_link/2`.** If
  its `start/2` does something else, everything it names is kept and nothing is shaken.
- Packages are kept whole. Tree shaking works on modules inside shared apps, and on whole
  packages.
- The release definition is set with `Mix.ProjectStack.merge_config/1`. That function is
  not documented, so it may change with a new Elixir version. The integration tests
  cover it.
