defmodule ImmReleaseManager.Components do
  @moduledoc """
  Reads component declarations. Each one is a keyword list:

    * `:children` - child specs started under the component's supervisor
    * `:http` - `[plug: MyRouter, port: 4000, port_env: "PORT"]`, served by Bandit
    * `:deps` - Mix dependencies only this component needs (shared ones may repeat)
    * `:paths` - source paths that belong to this component
    * `:requires` - other components it needs, built and started with it
    * `:default` - started in full server mode (default `true`)
    * `:burrito` - Burrito options for this component's binary
  """

  def all, do: Application.get_env(:imm_release_manager, :components, [])

  def names(components), do: Keyword.keys(components)

  def defaults(components), do: for({name, spec} <- components, Keyword.get(spec, :default, true), do: name)

  @doc "The named components plus everything they require, in declaration order."
  def expand(components, names) do
    closure = Enum.reduce(names, MapSet.new(), &add_required(components, &1, &2))
    components |> names() |> Enum.filter(&MapSet.member?(closure, &1))
  end

  defp add_required(components, name, seen) do
    if MapSet.member?(seen, name),
      do: seen,
      else:
        components |> spec!(name) |> Keyword.get(:requires, []) |> Enum.reduce(MapSet.put(seen, name), &add_required(components, &1, &2))
  end

  def spec!(components, name) do
    case List.keyfind(components, name, 0) do
      {_, spec} -> spec
      nil -> raise ArgumentError, "unknown component #{inspect(name)}, declared: #{inspect(names(components))}"
    end
  end

  @doc "Parses `\"api,worker\"` into declared component names."
  def parse(components, string) do
    string
    |> String.split([",", " "], trim: true)
    |> Enum.map(fn name -> Enum.find(names(components), &(Atom.to_string(&1) == name)) || spec!(components, name) end)
  end

  def children(spec), do: Keyword.get(spec, :children, []) ++ http_children(spec[:http])

  defp http_children(nil), do: []

  defp http_children(http) do
    port = System.get_env(Keyword.get(http, :port_env, "PORT")) || Keyword.get(http, :port, 4000)
    [{Bandit, plug: Keyword.fetch!(http, :plug), port: to_port(port)}]
  end

  defp to_port(port) when is_integer(port), do: port
  defp to_port(port), do: String.to_integer(port)

  @doc "OTP applications of the components' dependencies."
  def dep_apps(components, names) do
    components
    |> Keyword.take(names)
    |> Enum.flat_map(fn {_, spec} -> Enum.map(Keyword.get(spec, :deps, []), &dep_app/1) ++ http_apps(spec[:http]) end)
    |> Enum.uniq()
  end

  defp dep_app({name, opts}) when is_list(opts), do: Keyword.get(opts, :app, name)
  defp dep_app({name, _requirement, opts}), do: Keyword.get(opts, :app, name)
  defp dep_app({name, _requirement}), do: name

  defp http_apps(nil), do: []
  defp http_apps(_), do: [:bandit]

  def paths(components, names), do: components |> Keyword.take(names) |> Enum.flat_map(fn {_, spec} -> Keyword.get(spec, :paths, []) end)
end
