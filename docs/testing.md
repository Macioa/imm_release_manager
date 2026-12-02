# Testing

Both libraries must sit side by side, for example in `~/Documents/GitHub`.

```bash
# imm_release_manager: unit tests (fast)
IMM_DEP_MANAGER_PATH=../imm_dep_manager mix test

# imm_release_manager: builds and runs real releases of examples/demo (slow)
IMM_DEP_MANAGER_PATH=../imm_dep_manager mix test --only integration

# imm_dep_manager: package resolution, old and new settings
cd ../imm_dep_manager && mix test
```

| Objective | Test |
|---|---|
| No overrides boots every default component | `application_test`, `selection_test` |
| `ACTIVE_COMPONENTS` boots only those | `application_test`, `selection_test`, integration "narrows the full server release" |
| A component `RELEASE_NAME` boots only that component | `application_test`, `selection_test` |
| imm_dep_manager queue behavior is unchanged | `imm_dep_manager/test/deps_test.exs` "existing imm_queue behavior". It also passes against the old `mix.exs` |
| Full server declares every package | `deps_test` "full server" |
| One component declares only its packages, shared ones kept | `deps_test` "one component", "http adds bandit only" |
| Each release has the right steps and Burrito wiring | `build_test` |
| Worker release has no api packages and no api code | integration "release contents" |
| Worker build never compiled the api packages | integration "never compiled" |
| Worker boots, processes a job and exits, without api settings | integration "the worker boots" |
| Api boots and serves its health check | integration "serves its health check" |
| Api refuses to boot without its secret | integration "refuses to boot" |
| Worker code that uses an undeclared package fails its build | integration "fails the worker build", `check_test` |

Not covered: running a Burrito binary, because the test machine has no `zig`.

A Phoenix host was checked by hand in `imm_release_phx_sample`, a stock `mix phx.new`
app. `mix phx.server` runs both components. The worker release holds no Phoenix,
Plug, Bandit or Telemetry code: its `lib/` is 9.8 MB, against 27 MB for the full server.
The worker boots without `SECRET_KEY_BASE`, and the api serves `/api/health`.
