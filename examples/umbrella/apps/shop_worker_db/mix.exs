defmodule ShopWorkerDb.MixProject do
  use Mix.Project

  def project do
    [
      app: :shop_worker_db,
      version: "0.1.0",
      build_path: "../../_build",
      config_path: "../../config/config.exs",
      deps_path: "../../deps",
      lockfile: "../../mix.lock",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger],
      mod: {ShopWorkerDb.Application, []}
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:shop, in_umbrella: true},
      {:imm_dep_manager, github: "Macioa/imm_dep_manager"}
    ]
  end
end
