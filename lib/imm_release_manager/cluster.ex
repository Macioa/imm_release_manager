defmodule ImmReleaseManager.Cluster do
  @moduledoc """
  Clustering children. No component's code names the processes that join nodes
  (`Cluster.Supervisor`, `DNSCluster`) or watch them (a module calling
  `:net_kernel.monitor_nodes/1`), so shaking alone would drop them from every component.

  A shared Application that starts a node-joining child declares that the umbrella
  clusters: every component then keeps those children with it, so its nodes join the
  others. A component deployed as a single node opts out:

      config :imm_release_manager, standalone: [:my_app_worker]
  """

  @joiners [Elixir.Cluster.Supervisor, DNSCluster]

  @doc """
  The clustering children of `children` (`[child spec]`) a build of `components` keeps:
  none when the children join no nodes or every component is standalone. A node monitor
  is one of `umbrella` (the umbrella's modules): a package naming `:net_kernel` is not one.
  """
  def children(children, components, index, umbrella, standalone \\ standalone()) do
    clustering = Enum.filter(children, &clustering?(module(&1), index, umbrella))
    joins? = Enum.any?(clustering, &(module(&1) in @joiners))
    if joins? and not Enum.all?(components, &(&1 in standalone)), do: clustering, else: []
  end

  defp clustering?(module, index, umbrella),
    do: module in @joiners or (MapSet.member?(umbrella, module) and :net_kernel in (get_in(index, [module, :refs]) || []))

  defp module(child), do: ImmReleaseManager.Children.module(child)

  defp standalone, do: Application.get_env(:imm_release_manager, :standalone, [])
end
