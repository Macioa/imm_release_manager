defmodule ShopLedger.MixProject do
  use Mix.Project

  # A database app as immutable -add_db writes one: its own app and component, with its own
  # Application, that the core depends on. Components whose code never reaches it build without it.
  def project do
    [
      app: :shop_ledger,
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

  def application do
    [
      extra_applications: [:logger],
      mod: {ShopLedger.Application, []}
    ]
  end

  defp deps do
    [
      {:imm_dep_manager, github: "Macioa/imm_dep_manager"}
    ]
  end
end
