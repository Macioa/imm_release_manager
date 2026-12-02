defmodule ImmReleaseManager.Application do
  @moduledoc false
  use Application
  require Logger
  alias ImmReleaseManager.{Components, Selection}

  def start(_type, _args), do: start_link(Components.all(), System.get_env())

  @doc "Starts the active components' dependencies, then one supervisor per component."
  def start_link(components, env, opts \\ [name: ImmReleaseManager.Supervisor]) do
    active = Selection.active(components, env)
    {:ok, _} = components |> Components.dep_apps(active) |> Enum.filter(&present?/1) |> Application.ensure_all_started()
    Logger.info("imm_release_manager: starting #{inspect(active)}")
    Supervisor.start_link(Enum.map(active, &component_child(&1, components)), [strategy: :one_for_one] ++ opts)
  end

  defp component_child(name, components) do
    children = components |> Components.spec!(name) |> Components.children()
    %{id: name, type: :supervisor, start: {Supervisor, :start_link, [children, [strategy: :one_for_one]]}}
  end

  # A dependency the build left out, such as an `only: :dev` one
  defp present?(app), do: is_list(:code.lib_dir(app))
end
