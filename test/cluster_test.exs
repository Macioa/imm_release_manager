defmodule ImmReleaseManager.ClusterTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Cluster

  @index %{Shop.ClusterMonitor => %{refs: [:net_kernel, :telemetry]}, Shop.Repo => %{refs: [Ecto.Repo]}}
  @children [
    {DNSCluster, query: :ignore},
    {Elixir.Cluster.Supervisor, [[], [name: Shop.ClusterSupervisor]]},
    Shop.ClusterMonitor,
    Shop.Repo
  ]

  test "an Application that joins nodes keeps its joiners and node monitors" do
    assert Cluster.children(@children, [:shop_web], @index, []) == Enum.take(@children, 3)
  end

  test "a standalone component keeps no clustering children" do
    assert Cluster.children(@children, [:shop_worker], @index, [:shop_worker]) == []
  end

  test "a build with one clustered component keeps them" do
    assert length(Cluster.children(@children, [:shop_web, :shop_worker], @index, [:shop_worker])) == 3
  end

  test "a node monitor alone, without a joiner, keeps nothing" do
    assert Cluster.children([Shop.ClusterMonitor, Shop.Repo], [:shop_web], @index, []) == []
  end
end
