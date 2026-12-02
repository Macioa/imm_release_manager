defmodule Demo.MixProject do
  use Mix.Project

  def project,
    do: [
      app: :demo,
      version: "0.1.0",
      elixir: "~> 1.18",
      deps: deps(),
      aliases: [release: "imm.release"]
    ]

  defp deps do
    [
      {:imm_release_manager, path: "../.."},
      # Only while developing the two libraries side by side
      {:imm_dep_manager, path: "../../../imm_dep_manager", override: true, runtime: false}
    ]
  end
end
