defmodule ImmReleaseManager.Umbrella do
  @moduledoc """
  Finds the components. Every umbrella app is one, except the shared apps: those other
  umbrella apps depend on (`in_umbrella: true`). Nothing is declared.

  Components can be named in full (`my_app_api1`) or without the prefix all umbrella
  apps share (`api1`).
  """

  @doc "`%{app => [umbrella apps it depends on]}`."
  def apps do
    Mix.Project.apps_paths()
    |> Map.new(fn {app, path} -> {app, Mix.Project.in_project(app, path, fn _ -> umbrella_deps(Mix.Project.config()[:deps]) end)} end)
  end

  defp umbrella_deps(deps), do: for({name, opts} <- deps || [], is_list(opts), opts[:in_umbrella], do: name)

  @doc "Apps no other umbrella app depends on."
  def components(apps) do
    shared = apps |> Map.values() |> List.flatten() |> MapSet.new()
    apps |> Map.keys() |> Enum.reject(&MapSet.member?(shared, &1)) |> Enum.sort()
  end

  @doc "The shared umbrella apps the components need, through every level."
  def shared(apps, components), do: components |> Enum.flat_map(&needs(apps, &1)) |> Enum.uniq() |> Kernel.--(components)

  defp needs(apps, app), do: Map.get(apps, app, []) |> Enum.flat_map(&[&1 | needs(apps, &1)])

  @doc "`api1` for `my_app_api1` when every umbrella app starts with `my_app_`."
  def short_name(app, all_apps) do
    prefix = prefix(all_apps)
    name = Atom.to_string(app)
    if prefix != "" and name != prefix and String.starts_with?(name, prefix), do: String.replace_prefix(name, prefix, ""), else: name
  end

  defp prefix(all_apps) do
    words = Enum.map(all_apps, &(&1 |> Atom.to_string() |> String.split("_")))

    words
    |> Enum.zip()
    |> Enum.take_while(&(&1 |> Tuple.to_list() |> Enum.uniq() |> length() == 1))
    |> Enum.map_join(&(elem(&1, 0) <> "_"))
    |> then(&if(length(all_apps) > 1, do: &1, else: ""))
  end

  @doc "The component a full or short name means."
  def find!(components, all_apps, name) do
    Enum.find(components, &(Atom.to_string(&1) == name or short_name(&1, all_apps) == name)) ||
      Mix.raise("Unknown component #{inspect(name)}. Components: #{Enum.map_join(components, ", ", &short_name(&1, all_apps))}")
  end
end
