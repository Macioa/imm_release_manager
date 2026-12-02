defmodule ImmReleaseManager.Selection do
  @moduledoc """
  Chooses the components that run, from the environment:

    1. `ACTIVE_COMPONENTS=api,worker` (runtime, no rebuild)
    2. `RELEASE_NAME` of a component release (`worker`, `api__worker`)
    3. every component with `default: true`

  Only components built into the release can run. A component release named
  `worker` holds only the worker's code, so asking it for `api` logs a warning.
  """
  require Logger
  alias ImmReleaseManager.Components

  @separator "__"

  def active(components, env) do
    built = built(components, env["RELEASE_NAME"])
    requested = components |> requested(env) |> then(&Components.expand(components, &1))
    warn_missing(requested -- built)
    Enum.filter(requested, &(&1 in built))
  end

  defp requested(components, %{"ACTIVE_COMPONENTS" => names}) when names not in [nil, ""], do: Components.parse(components, names)
  defp requested(components, env), do: release_components(components, env["RELEASE_NAME"]) || Components.defaults(components)

  defp built(components, release_name), do: release_components(components, release_name) || Components.names(components)

  @doc "Components in a release name, or nil when it is not a component release."
  def release_components(_components, nil), do: nil

  def release_components(components, release_name) do
    parts = String.split(release_name, @separator)
    names = Enum.map(parts, fn part -> Enum.find(Components.names(components), &(Atom.to_string(&1) == part)) end)
    if Enum.all?(names), do: Components.expand(components, names)
  end

  @doc "Release name for the named components: `worker`, `api__worker`."
  def release_name(names), do: names |> Enum.map_join(@separator, &Atom.to_string/1) |> String.to_atom()

  defp warn_missing([]), do: :ok
  defp warn_missing(names), do: Logger.warning("imm_release_manager: #{inspect(names)} not built into this release, skipped")
end
