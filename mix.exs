defmodule ImmReleaseManager.MixProject do
  use Mix.Project

  def project do
    [
      app: :imm_release_manager,
      version: "0.0.5",
      elixir: "~> 1.18",
      deps: [],
      aliases: [test: "test --exclude integration"]
    ]
  end

  def application, do: [mod: {ImmReleaseManager.Application, []}, extra_applications: [:logger]]
end
