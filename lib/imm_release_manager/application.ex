defmodule ImmReleaseManager.Application do
  @moduledoc false
  # In a release, components are only loaded: this starts the active ones.
  # Under Mix (`mix phx.server`) every umbrella app is started by Mix, so it does nothing.
  use Application
  require Logger
  alias ImmReleaseManager.{Plan, Selection}

  def start(_type, _args) do
    start_components(Plan.read())
    Supervisor.start_link([], strategy: :one_for_one, name: ImmReleaseManager.Supervisor)
  end

  defp start_components(nil), do: :ok

  defp start_components(%{built: built}) do
    active = Selection.active(built, System.get_env())
    Logger.info("imm_release_manager: starting #{inspect(active)}")
    {:ok, _} = Application.ensure_all_started(active)
  end
end
