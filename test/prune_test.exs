defmodule ImmReleaseManager.PruneTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Prune

  test "runtime.exs calls count; modules it only mentions do not" do
    source = """
    import Config
    keys = MyApp.Infisical.ConfigProvider.pull_keys(:my_app, config_env())
    config :my_app, MyApp.Repo, url: System.get_env("DATABASE_URL")
    if Code.ensure_loaded?(MyApp.AuthRepo), do: config(:my_app, MyApp.AuthRepo, url: "x")
    """

    assert Enum.sort(Prune.calls(source)) == [Code, MyApp.Infisical.ConfigProvider, System]
  end
end
