defmodule ImmReleaseManager.TestComponents do
  @moduledoc false

  def components do
    [
      core: [children: [{Agent, fn -> :core end}], deps: [{:jason, "~> 1.4"}], paths: ["lib/app/core"], default: true],
      api: [http: [plug: App.Router, port: 4001], deps: [{:plug, "~> 1.16"}], paths: ["lib/app_web"], requires: [:core]],
      worker: [children: [{Agent, fn -> :worker end}], deps: [{:req, "~> 0.5", app: :req}], paths: ["lib/app/worker"], requires: [:core]],
      scheduler: [children: [], paths: ["lib/app/scheduler"], default: false]
    ]
  end
end
