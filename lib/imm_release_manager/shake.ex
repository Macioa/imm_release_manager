defmodule ImmReleaseManager.Shake do
  @moduledoc """
  Tree shaking. Pure: works on an index of modules and apps.

  Starts from the components' apps and repeats until nothing changes:

    * every module of an included package or component is kept, except protocol
      implementations for structs nothing keeps
    * shared (umbrella library) apps are kept module by module: their Application
      module, and every module kept code names. What an Application module names does
      not count: its children are shaken separately (`ImmReleaseManager.Children`), and
      the kept ones are passed as `roots`.
    * a package is included when kept code names one of its modules, or an included
      app requires it (optional dependencies only count when named)

  ## Arguments

    * `index` - `%{module => %{refs: [atom], impl_for: module | nil}}`
    * `apps` - `%{app => %{modules: [module], required: [app], shared: boolean, mod: module | nil}}`
    * `components` - the apps the build is for
  """

  @doc "`{kept_modules, included_apps}`, both MapSets. `roots` are modules kept whatever happens."
  def run(index, apps, components, roots \\ []) do
    owners = for {app, %{modules: modules}} <- apps, module <- modules, into: %{}, do: {module, app}
    step(index, apps, owners, {MapSet.new(roots), MapSet.new(components)})
  end

  @doc """
  Every atom kept code names. Left out: Application modules of shared apps (their children
  are shaken separately) and Mix tasks (development tooling, never run in a release).
  """
  def named(index, apps, kept), do: kept |> naming(apps) |> Enum.flat_map(&refs(index, &1)) |> MapSet.new()

  @doc "Every atom kept umbrella code (components and shared apps) names. Packages naming a module keep no child."
  def named_by_umbrella(index, apps, kept, owners \\ nil) do
    owners = owners || for({app, %{modules: modules}} <- apps, module <- modules, into: %{}, do: {module, app})
    kept |> naming(apps) |> Enum.filter(&umbrella?(apps, owners[&1])) |> Enum.flat_map(&refs(index, &1)) |> MapSet.new()
  end

  defp naming(kept, apps), do: Enum.reject(kept, &(&1 in started_modules(apps) or mix_task?(&1)))

  defp started_modules(apps), do: for({_, %{shared: true, mod: module}} <- apps, module != nil, do: module)
  defp mix_task?(module), do: String.starts_with?(Atom.to_string(module), "Elixir.Mix.")

  # Packages named by kept code. Umbrella code brings any package it names. A package's code
  # naming another package is an optional integration (Plug naming Phoenix): it only counts
  # when an umbrella app in the build declares that package (ecto_sql naming the app's postgrex).
  defp packages_named(index, apps, owners, kept, included) do
    declared =
      for app <- included,
          dep <- if(umbrella?(apps, app), do: apps[app].required, else: []) ++ Map.get(apps[app] || %{}, :declares, []),
          into: MapSet.new(),
          do: dep

    for module <- naming(kept, apps),
        ref <- refs(index, module),
        app = owners[ref],
        app != nil and not shared?(apps, app),
        umbrella?(apps, owners[module]) or MapSet.member?(declared, app),
        uniq: true,
        do: app
  end

  defp umbrella?(apps, app), do: get_in(apps, [app, :umbrella]) == true

  defp step(index, apps, owners, {kept, included} = state) do
    whole_apps =
      for app <- included,
          not shared?(apps, app),
          module <- apps[app][:modules] || [],
          impl_needed?(index[module], kept, owners),
          do: module

    started = for app <- included, shared?(apps, app), module = apps[app][:mod], module != nil, do: module
    shared_impls = for app <- included, shared?(apps, app), module <- apps[app].modules, impl_of_kept?(index[module], kept), do: module
    shared_named = index |> named(apps, kept) |> Enum.filter(&(Map.has_key?(owners, &1) and shared?(apps, owners[&1])))

    # A root in a package (Phoenix.PubSub for a kept PubSub child) brings its package
    roots = for module <- kept, app = owners[module], app != nil, not shared?(apps, app), not MapSet.member?(included, app), do: app

    included =
      included
      |> MapSet.union(MapSet.new(packages_named(index, apps, owners, kept, included) ++ roots))
      |> with_required(apps)

    kept = kept |> MapSet.union(MapSet.new(whole_apps ++ started ++ shared_impls ++ shared_named))
    next = {kept, included}
    if next == state, do: state, else: step(index, apps, owners, next)
  end

  # A shared app's own requirements do not count: its .app is rewritten to what its kept modules name
  defp with_required(included, apps) do
    required =
      included |> Enum.reject(&shared?(apps, &1)) |> Enum.flat_map(&(apps[&1][:required] || [])) |> Enum.filter(&Map.has_key?(apps, &1))

    MapSet.union(included, MapSet.new(required))
  end

  defp shared?(apps, app), do: get_in(apps, [app, :shared]) == true

  # An implementation for a struct of a known app is needed only when that struct is kept
  defp impl_needed?(%{impl_for: struct}, kept, owners) when struct != nil,
    do: MapSet.member?(kept, struct) or not Map.has_key?(owners, struct)

  defp impl_needed?(_info, _kept, _owners), do: true

  # Shared code: an implementation is kept with its struct, though nothing names it
  defp impl_of_kept?(%{impl_for: struct}, kept) when struct != nil, do: MapSet.member?(kept, struct)
  defp impl_of_kept?(_info, _kept), do: false

  defp refs(index, module), do: get_in(index, [module, :refs]) || []
end
