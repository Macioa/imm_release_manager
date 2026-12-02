import Config

config :imm_release_manager,
  components: [
    api: [
      http: [plug: Demo.Api.Router, port: 4000],
      deps: [{:plug, "~> 1.16"}, {:jason, "~> 1.4"}],
      paths: ["lib/demo/api"]
    ],
    worker: [children: [Demo.Worker.Runner], paths: ["lib/demo/worker"]]
  ]
