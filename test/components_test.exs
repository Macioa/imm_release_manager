defmodule ImmReleaseManager.ComponentsTest do
  use ExUnit.Case, async: true
  import ImmReleaseManager.TestComponents
  alias ImmReleaseManager.Components

  test "expand adds required components, in declaration order" do
    assert Components.expand(components(), [:worker, :api]) == [:core, :api, :worker]
  end

  test "requires cycles terminate" do
    cyclic = [a: [requires: [:b]], b: [requires: [:a]]]
    assert Components.expand(cyclic, [:a]) == [:a, :b]
  end

  test "dependency apps honor :app and http adds bandit" do
    assert Components.dep_apps(components(), [:api]) == [:plug, :bandit]
    assert Components.dep_apps(components(), [:core, :worker]) == [:jason, :req]
  end

  test "http becomes a Bandit child on the configured port" do
    assert Components.children(Keyword.fetch!(components(), :api)) == [{Bandit, plug: App.Router, port: 4001}]
  end

  test "http port comes from its env var when set" do
    System.put_env("IMM_TEST_PORT", "4555")
    spec = [http: [plug: App.Router, port_env: "IMM_TEST_PORT"]]
    assert Components.children(spec) == [{Bandit, plug: App.Router, port: 4555}]
  after
    System.delete_env("IMM_TEST_PORT")
  end
end
