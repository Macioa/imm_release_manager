defmodule ImmReleaseManager.Selection do
  @moduledoc """
  The components that run in a release: `ACTIVE_COMPONENTS=api1,worker_a` if set,
  otherwise every component the release holds. Names may be full (`my_app_api1`) or
  end the app name (`api1`). A component the release does not hold is skipped with a warning.
  """
  require Logger

  def active(built, env) do
    case env["ACTIVE_COMPONENTS"] do
      blank when blank in [nil, ""] -> built
      names -> names |> String.split([",", " "], trim: true) |> Enum.flat_map(&match(built, &1))
    end
  end

  defp match(built, name) do
    case Enum.filter(built, &matches?(&1, name)) do
      [] -> warn(name)
      found -> found
    end
  end

  def matches?(app, name), do: Atom.to_string(app) == to_string(name) or String.ends_with?(Atom.to_string(app), "_#{name}")

  defp warn(name) do
    Logger.warning("imm_release_manager: #{name} is not in this release, skipped")
    []
  end
end
