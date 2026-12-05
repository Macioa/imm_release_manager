defmodule ImmReleaseManager.Umbrella do
  alias ImmReleaseManager.Ui

  @moduledoc """
  Finds the components.

  Declared, when `config :imm_release_manager, components: [name: :umbrella_app, ...]`
  is set: each name is a component, made of that umbrella app.

  Otherwise found: every umbrella app is one, except the shared apps other umbrella apps
  depend on (`in_umbrella: true`). They can be named in full (`my_app_api1`) or without
  the prefix all umbrella apps share (`api1`).
  """

  @doc "`%{app => [umbrella apps it depends on]}`."
  def apps do
    Mix.Project.apps_paths()
    |> Map.new(fn {app, path} -> {app, Mix.Project.in_project(app, path, fn _ -> umbrella_deps(Mix.Project.config()[:deps]) end)} end)
  end

  defp umbrella_deps(deps), do: for({name, opts} <- deps || [], is_list(opts), opts[:in_umbrella], do: name)

  @doc "The declared components' apps, in declaration order, or the apps no other umbrella app depends on."
  def components(apps, declared \\ declared()) do
    case declared do
      [] -> found(apps)
      declared -> Enum.map(declared, fn {name, app} -> check_app!(apps, name, app) end)
    end
  end

  # UIs (apps/*_ui) are components too
  defp found(apps) do
    shared = apps |> Map.values() |> List.flatten() |> MapSet.new()
    Enum.sort((apps |> Map.keys() |> Enum.reject(&MapSet.member?(shared, &1))) ++ Ui.apps())
  end

  defp check_app!(apps, name, app) do
    if Map.has_key?(apps, app) or Ui.ui?(app),
      do: app,
      else:
        Mix.raise("Component #{name} names #{inspect(app)}, which is not an umbrella app or UI: #{inspect(Map.keys(apps) ++ Ui.apps())}")
  end

  @doc """
  `config :imm_release_manager, components:` as `{name, app}`, `[]` when not declared.
  A database is declared `name: {:app, db: aspects}`; it is a component like any other.
  A mobile app (`name: {:app, mobile: targets}`) is left out: it is never built by mix.
  """
  def declared(config \\ config()),
    do: for({name, app, kind} <- Enum.map(config, &entry/1), kind != :mobile, do: {name, app})

  @doc """
  The declared mobile apps, `{name, app, targets}`: `name: {:app, mobile: [:android, :ios]}`.
  They are listed with the components, but each is compiled for Android or iOS on its own.
  """
  def mobiles(config \\ config()), do: for({name, {app, opts}} <- config, is_list(opts), opts[:mobile], do: {name, app, opts[:mobile]})

  @doc "The declared databases, `{name, app, aspects}`: `aspects` such as `[:time_series, :vector]`, `[]` for a plain one."
  def dbs(config \\ config()), do: for({name, app, {:db, aspects}} <- Enum.map(config, &entry/1), do: {name, app, aspects})

  defp config, do: Application.get_env(:imm_release_manager, :components, [])

  defp entry({name, {app, opts}}) when is_list(opts), do: {name, app, if(opts[:mobile], do: :mobile, else: kind(opts[:db]))}
  defp entry({name, app}), do: {name, app, :app}

  defp kind(nil), do: :app
  defp kind(aspects), do: {:db, aspects}

  @doc "The shared umbrella apps the components need, through every level."
  def shared(apps, components), do: components |> Enum.flat_map(&needs(apps, &1)) |> Enum.uniq() |> Kernel.--(components)

  defp needs(apps, app), do: Map.get(apps, app, []) |> Enum.flat_map(&[&1 | needs(apps, &1)])

  @doc "The component's name: its declared name, or `api1` for `my_app_api1` when every umbrella app starts with `my_app_`."
  def short_name(app, all_apps, declared \\ declared()) do
    case Enum.find(declared, &(elem(&1, 1) == app)) do
      {name, _} -> Atom.to_string(name)
      nil -> found_name(app, all_apps)
    end
  end

  defp found_name(app, all_apps) do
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

  @doc "The component a name or app name means."
  def find!(components, all_apps, name) do
    Enum.find(components, &(Atom.to_string(&1) == name or short_name(&1, all_apps) == name)) ||
      Mix.raise("Unknown component #{inspect(name)}. Components: #{Enum.map_join(components, ", ", &short_name(&1, all_apps))}")
  end
end
