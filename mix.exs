defmodule ImmReleaseManager.MixProject do
  use Mix.Project

  def project do
    [
      app: :imm_release_manager,
      version: "0.1.0",
      elixir: "~> 1.18",
      deps: deps(),
      elixirc_paths: if(Mix.env() == :test, do: ["lib", "test/support"], else: ["lib"]),
      aliases: [test: "test --exclude integration"]
    ]
  end

  def application, do: [mod: {ImmReleaseManager.Application, []}, extra_applications: [:logger]]

  # imm_dep_manager has no runtime code: it only declares the packages the components need.
  # IMM_DEP_MANAGER_PATH points at a local checkout while developing both libraries.
  defp deps, do: [{:imm_dep_manager, dep_manager_source() ++ [runtime: false]}]

  defp dep_manager_source do
    case System.get_env("IMM_DEP_MANAGER_PATH") do
      nil -> [github: "Macioa/imm_dep_manager", branch: "imm_release_manager_components"]
      path -> [path: path]
    end
  end
end
