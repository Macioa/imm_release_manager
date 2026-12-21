defmodule ImmReleaseManager.Prune do
  @moduledoc """
  Applies tree shaking to a component build. From the build directory it deletes the
  shared modules and the packages the components never reach, recompiles each shared
  app's Application module to start only the children the components use, and rewrites
  each shared app's .app to match, so the release cannot hold the rest.

  A shared Application child is kept when kept code or the components' config names one
  of the modules in its spec: `Shop.Repo`, or `Shop.PubSub` in `{Phoenix.PubSub, name: Shop.PubSub}`.
  Clustering children are kept too, unless the component is standalone (`ImmReleaseManager.Cluster`).
  """
  alias ImmReleaseManager.{Children, Cluster, Index, Packages, Queues, Shake}

  @doc """
  What the components reach, without changing the build:
  `%{apps, kept: MapSet of modules, included: MapSet of apps, children: [child spec], starts}`.
  """
  def analyze(components, shared, dep_apps, runtime_calls \\ runtime_calls()) do
    all = components ++ shared ++ dep_apps
    # imm_dep_manager declares every package the app may use: what it requires counts for nothing
    apps = all |> Index.apps(shared, components ++ shared) |> pass_through(:imm_dep_manager, Packages.by_app())
    apps = declare_queue_packages(apps, components ++ shared)
    index = Index.modules(all)
    # Modules config/runtime.exs calls run at every boot, so they count as named
    config = components |> Enum.flat_map(&module_config/1) |> atoms() |> MapSet.new() |> MapSet.union(MapSet.new(runtime_calls))
    # A shared app the components never reach is in the workspace without its code (a database
    # the component does not use): its .app still names an Application module it does not hold
    starts = for app <- shared, module = apps[app].mod, module in apps[app].modules, do: {app, module, Children.of(module)}
    # This library starts the components, so it is in every release
    {kept, included, children} = settle(index, apps, [:imm_release_manager | components], config, starts, MapSet.new())
    # A channel on a function (`process_on: [orders: :lambda]`) consumes there, not in this release
    children = Children.drop(children, Queues.function_workers())
    %{apps: apps, index: index, kept: kept, included: included, children: children, starts: starts}
  end

  # The queue config, not an app, asks for imm_queue's optional packages
  defp declare_queue_packages(%{imm_queue: info} = apps, umbrella) do
    packages = umbrella |> Enum.flat_map(&apps[&1].modules) |> Queues.packages()
    Map.put(apps, :imm_queue, Map.put(info, :declares, Map.get(info, :declares, []) ++ packages))
  end

  defp declare_queue_packages(apps, _umbrella), do: apps

  # Packages grouped by app: each app declares its own (ecto_sql naming the core's postgrex).
  # One list: every package counts as declared.
  defp pass_through(apps, app, by_app) do
    apps = if Map.has_key?(apps, app), do: Map.update!(apps, app, &declares(%{&1 | required: []}, by_app, &1.required)), else: apps
    if by_app, do: Map.new(apps, fn {name, info} -> {name, declares(info, Map.get(by_app, name), info[:declares])} end), else: apps
  end

  defp declares(info, nil, current), do: Map.put(info, :declares, current || [])
  defp declares(info, by_app, _current) when is_map(by_app), do: Map.put(info, :declares, [])
  defp declares(info, names, _current), do: Map.put(info, :declares, names)

  @doc "Returns `%{shared_modules_dropped: [module], packages_dropped: [app], children_dropped: [module]}`."
  def run(components, shared, dep_apps, runtime_calls \\ runtime_calls()) do
    all = components ++ shared ++ dep_apps
    %{apps: apps, kept: kept, included: included, children: children, starts: starts} = analyze(components, shared, dep_apps, runtime_calls)

    dropped_modules = for app <- shared, module <- apps[app].modules, not MapSet.member?(kept, module), do: {app, module}
    dropped_packages = Enum.reject(dep_apps, &MapSet.member?(included, &1))
    dropped_children = for {_, _, {:ok, all}} <- starts, child <- all, child not in children, do: Children.module(child)

    Enum.each(dropped_modules, fn {app, module} -> File.rm!(Path.join(ebin(app), "#{module}.beam")) end)

    for {app, module, {:ok, _}} <- starts,
        MapSet.member?(kept, module),
        do: Children.rewrite!(module, Enum.map(children, &Children.module/1), ebin(app))

    Enum.each(shared, &rewrite_app_file(&1, Enum.filter(apps[&1].modules, fn m -> MapSet.member?(kept, m) end), dropped_packages))
    # imm_dep_manager requires every package it declared, including ones dropped here
    if :imm_dep_manager in dep_apps, do: rewrite_app_file(:imm_dep_manager, apps[:imm_dep_manager].modules, dropped_packages)
    # Also packages left in the build directory by an older dependency list
    stale = for dir <- File.ls!(lib_dir()), String.to_atom(dir) not in all, do: String.to_atom(dir)
    Enum.each(dropped_packages ++ stale, &remove_package/1)

    %{
      shared_modules_dropped: Enum.map(dropped_modules, &elem(&1, 1)),
      packages_dropped: dropped_packages,
      children_dropped: dropped_children
    }
  end

  # Kept children name more code, which may name more children: repeat until nothing changes
  defp settle(index, apps, components, config, starts, roots) do
    {kept, included} =
      Shake.run(
        index,
        apps,
        components,
        MapSet.to_list(roots) ++ shared_named(apps, config) ++ config_packages(apps, config) ++ start_calls(index, starts)
      )

    # A child is kept when the components' own code or config names it, not a package
    named = index |> Shake.named_by_umbrella(apps, kept) |> MapSet.union(config)

    # Clustering children are named by nothing, but join this component's nodes to the others
    started = for {app, _, {:ok, all}} <- starts, app in included, child <- all, do: child
    umbrella = for {_app, %{umbrella: true, modules: modules}} <- apps, module <- modules, into: MapSet.new(), do: module
    clustering = Cluster.children(started, components -- [:imm_release_manager], index, umbrella)
    children = Enum.filter(started, &(&1 in clustering or Enum.any?(aliases(&1), fn alias -> MapSet.member?(named, alias) end)))

    # An Application module whose children cannot be read keeps everything it names
    unread = for {app, module, :error} <- starts, app in included, ref <- index[module].refs, do: ref
    next = MapSet.new(Enum.flat_map(children, &aliases/1) ++ unread)
    if next == roots, do: {kept, included, children}, else: settle(index, apps, components, config, starts, next)
  end

  # What a shared Application calls while building its children (`ImmQueue.children([...])`)
  # runs at every boot, unlike the children it lists
  defp start_calls(index, starts), do: for({_, module, _} <- starts, call <- index[module].calls, call != module, do: call)

  # `config :app_web, Endpoint, adapter: Bandit.PhoenixAdapter`: a package module a component's
  # config names brings its package
  defp config_packages(apps, config),
    do:
      for(
        {_app, %{shared: false, umbrella: false, modules: modules}} <- apps,
        module <- modules,
        MapSet.member?(config, module),
        do: module
      )

  # `config :shop_web, ..., render_errors: [formats: [json: Shop.ErrorJSON]]`: shared modules
  # a component's config names are kept
  defp shared_named(apps, config),
    do: for({_app, %{shared: true, modules: modules}} <- apps, module <- modules, MapSet.member?(config, module), do: module)

  @doc """
  Modules `config/runtime.exs` calls, such as `MyApp.Keys.pull(...)`. A module it only
  mentions (`config :my_app, MyApp.Repo, ...`, `Code.ensure_loaded?(MyApp.Repo)`) is not called.
  """
  def runtime_calls(path \\ Path.join(Path.dirname(Mix.Project.config()[:config_path]), "runtime.exs")) do
    if File.regular?(path), do: path |> File.read!() |> calls(), else: []
  end

  def calls(source) do
    {_, calls} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {{:., _, [{:__aliases__, _, parts}, _fun]}, _, _} = node, acc when is_list(parts) -> {node, [Module.concat(parts) | acc]}
        node, acc -> {node, acc}
      end)

    Enum.uniq(calls)
  end

  @doc """
  The config a component's code reads at runtime: values under module keys
  (`config :app, MyApp.Endpoint, pubsub_server: MyApp.PubSub`). Settings such as
  `ecto_repos:` or `generators:` serve Mix tasks, so they keep nothing in a release.
  """
  def module_config(app), do: for({key, value} <- Application.get_all_env(app), alias?(key), do: value)

  defp alias?(atom), do: atom |> Atom.to_string() |> String.starts_with?("Elixir.")

  # Module names only: `:ignore` or `:name` in a child's options name nothing
  defp aliases(child), do: child |> atoms() |> Enum.filter(&alias?/1)

  defp atoms(atom) when is_atom(atom), do: [atom]
  defp atoms(term) when is_tuple(term), do: term |> Tuple.to_list() |> atoms()
  defp atoms([head | tail]), do: atoms(head) ++ atoms(tail)
  defp atoms(%{} = map), do: map |> Map.to_list() |> atoms()
  defp atoms(_), do: []

  # Off the code path too, or the release would still find an optional package (jason's decimal)
  defp remove_package(app) do
    Code.delete_path(ebin(app))
    File.rm_rf!(Path.join(lib_dir(), Atom.to_string(app)))
  end

  defp lib_dir, do: Path.join(Mix.Project.build_path(), "lib")
  defp ebin(app), do: Path.join([lib_dir(), Atom.to_string(app), "ebin"])

  defp rewrite_app_file(app, modules, dropped_packages) do
    path = Path.join(ebin(app), "#{app}.app")
    {:ok, [{:application, ^app, props}]} = :file.consult(path)

    props =
      props |> Keyword.put(:modules, modules) |> Keyword.update!(:applications, &(&1 -- dropped_packages)) |> without_missing_mod(modules)

    File.write!(path, :io_lib.format(~c"~p.~n", [{:application, app, props}]))
  end

  # An app without its Application module starts as a library app, so the release can boot it
  defp without_missing_mod(props, modules) do
    case props[:mod] do
      {module, _} -> if module in modules, do: props, else: Keyword.delete(props, :mod)
      _ -> props
    end
  end
end
