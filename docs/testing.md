# Testing

```bash
mix test                        # unit tests: tree shaking, names, runtime selection
mix test --only integration     # builds and runs every release of examples/umbrella (about 8 minutes)
```

`examples/umbrella` comes from `mix phx.new shop --umbrella`. It adds a Plug API
(`shop_api1`) and two workers (`shop_worker_a`, `shop_worker_b`) next to the Phoenix API
(`shop_web`). They all share the core app `shop`, where each module is used by a
different component.

| Objective | Test |
|---|---|
| Every component runs in one VM | Checked by hand: `mix phx.server` serves both APIs and runs both workers |
| A component release holds only the shared code it reaches | integration "tree shaking", `shake_test` |
| ...and only the packages that code uses | integration "tree shaking", `shake_test` |
| A protocol implementation stays with its struct | integration "web holds...", `shake_test` |
| A package's implementation for an unused struct does not pull its package in | `shake_test` |
| Code nobody uses is in no component release | `shake_test`, integration "the server holds everything" |
| The server release holds everything | integration |
| A worker boots without the web's secrets and runs its job | integration "worker_a boots" |
| Each API serves from its shaken release | integration "api1 serves", "web serves" |
| ACTIVE_COMPONENTS runs part of a release | integration, `selection_test` |
| Components are found with no declaration | `selection_test` "components are the umbrella apps..." |

Not covered: running a Burrito binary, because the test machine has no `zig`.
