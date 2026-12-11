defmodule Mix.Tasks.Imm.Release.Queues do
  @shortdoc "Prints each imm_queue channel's app, owning release and publishing releases as JSON"
  @moduledoc """
  Which releases include each imm_queue channel's app, for queue ownership and publish grants.

      mix imm.release.queues
      mix imm.release.queues web=web,orders_queue worker=order_worker

  Each argument `name=component,...` is one release; without any, each component is its own
  release. Prints `ImmReleaseManager.Queues.ownership/3` as JSON:

      {"orders":{"app":"shop_orders_queue","owner":"worker","publishers":["web","worker"]}}
  """
  use Mix.Task
  alias ImmReleaseManager.{Queues, Umbrella}

  @impl true
  def run(args) do
    Mix.Task.run("loadconfig", [])
    apps = Umbrella.apps()
    releases = if args == [], do: nil, else: Enum.map(args, &release(&1, apps))
    apps |> Queues.ownership(releases) |> JSON.encode!() |> Mix.shell().info()
  end

  defp release(arg, apps) do
    [name, names] = String.split(arg, "=", parts: 2)
    all = Map.keys(apps)
    {name, names |> String.split(",", trim: true) |> Enum.map(&Umbrella.find!(Umbrella.components(apps), all, &1))}
  end
end
