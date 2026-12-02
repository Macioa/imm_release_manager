defmodule ImmReleaseManager.ApplicationTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Application

  # Children that need no packages, so the supervisor can really start
  defp components do
    [
      core: [children: [{Agent, fn -> :core end}]],
      api: [children: [{Agent, fn -> :api end}], requires: [:core]],
      worker: [children: [{Agent, fn -> :worker end}], requires: [:core]],
      scheduler: [children: [{Agent, fn -> :scheduler end}], default: false]
    ]
  end

  defp started(env) do
    {:ok, sup} = Application.start_link(components(), env, [])
    ids = sup |> Supervisor.which_children() |> Enum.map(&elem(&1, 0)) |> Enum.sort()
    Supervisor.stop(sup)
    ids
  end

  test "boots every default component under its own supervisor" do
    assert started(%{}) == [:api, :core, :worker]
  end

  test "ACTIVE_COMPONENTS boots only those components" do
    assert started(%{"ACTIVE_COMPONENTS" => "worker"}) == [:core, :worker]
    assert started(%{"ACTIVE_COMPONENTS" => "scheduler"}) == [:scheduler]
  end

  test "a component RELEASE_NAME boots only that component" do
    assert started(%{"RELEASE_NAME" => "api"}) == [:api, :core]
  end
end
