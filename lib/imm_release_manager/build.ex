defmodule ImmReleaseManager.Build do
  @moduledoc """
  Turns a component selection into the Mix settings of one release build:
  the sources to compile and the release definition.
  """
  alias ImmReleaseManager.{Components, Selection}

  @doc "Release name and components for `mix release [names]`. No names builds the full server."
  def target(components, []), do: {nil, Components.names(components)}
  def target(components, names), do: {Selection.release_name(names), Components.expand(components, names)}

  @doc """
  Source files to compile: `base` paths without the paths of components left out.
  A path claimed by a built component is kept even if another component claims it too.
  """
  def elixirc_paths(base, components, selected) do
    kept = Components.paths(components, selected)
    dropped = components |> Components.paths(Components.names(components) -- selected) |> Kernel.--(kept) |> Enum.map(&Path.expand/1)

    if dropped == [],
      do: base,
      else: base |> Enum.flat_map(&sources/1) |> Enum.reject(&under_any?(&1, dropped))
  end

  defp sources(path) do
    if File.dir?(path), do: Path.wildcard(Path.join(path, "**/*.ex")), else: [path]
  end

  defp under_any?(file, dirs), do: Enum.any?(dirs, &(Path.expand(file) == &1 or String.starts_with?(Path.expand(file), &1 <> "/")))

  @doc """
  The release definition. Component dependencies are loaded, not started:
  `ImmReleaseManager.Application` starts the ones the active components need.
  """
  def release(components, selected, burrito) do
    apps = components |> Components.dep_apps(selected) |> Enum.map(&{&1, :load})
    burrito = burrito(components, selected, burrito)

    [applications: [imm_release_manager: :permanent] ++ apps, steps: steps(burrito)] ++
      if(burrito, do: [burrito: burrito], else: [])
  end

  # A single component's own :burrito options win over the global ones
  defp burrito(components, [name], global), do: components |> Components.spec!(name) |> Keyword.get(:burrito, global)
  defp burrito(_components, _selected, global), do: global

  # Captured at runtime so this library compiles without Burrito
  defp steps(nil), do: [:assemble]
  defp steps(_burrito), do: [:assemble, Function.capture(Burrito, :wrap, 1)]
end
