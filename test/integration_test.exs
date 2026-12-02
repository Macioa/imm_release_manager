defmodule ImmReleaseManager.IntegrationTest do
  @moduledoc """
  Builds real releases of examples/demo and runs them. Slow: `mix test --only integration`.
  The demo uses ../imm_dep_manager, so both repositories must sit side by side.
  """
  use ExUnit.Case, async: false
  @moduletag :integration

  @demo Path.expand("../examples/demo", __DIR__)
  @windows match?({:win32, _}, :os.type())
  @api_only ~w(bandit plug jason thousand_island telemetry)

  setup_all do
    {_, 0} = mix(["deps.get"])
    Enum.each([["worker"], ["--", "api"], []], &({_, 0} = mix(["release" | &1] ++ ["--overwrite"])))
    :ok
  end

  describe "release contents" do
    test "the worker release has no api code or api packages" do
      assert apps("prod-worker", "worker") |> MapSet.intersection(MapSet.new(@api_only)) |> Enum.empty?()
      assert modules("prod-worker", "worker") == ["Elixir.Demo.Greeting", "Elixir.Demo.Worker.Runner"]
    end

    test "the worker build never compiled the api packages" do
      built = @demo |> Path.join("_build/prod-worker/lib") |> File.ls!()
      assert built -- ["demo", "imm_dep_manager", "imm_release_manager"] == []
    end

    test "the api release has the api packages and no worker code" do
      assert MapSet.subset?(MapSet.new(@api_only), apps("prod-api", "api"))
      assert modules("prod-api", "api") == ["Elixir.Demo.Api.Router", "Elixir.Demo.Greeting"]
    end

    test "the full server release has everything" do
      assert MapSet.subset?(MapSet.new(@api_only), apps("prod", "demo"))
      assert modules("prod", "demo") == ["Elixir.Demo.Api.Router", "Elixir.Demo.Greeting", "Elixir.Demo.Worker.Runner"]
    end
  end

  describe "running releases" do
    test "the worker boots without api settings, processes a job and exits" do
      {out, 0} = run_release("prod-worker", "worker", [{"WORKER_JOB", "job"}, {"WORKER_ONCE", "1"}, {"API_TOKEN", nil}, {"PORT", nil}])
      assert out =~ "starting [:worker]"
      assert out =~ "worker processed: JOB!"
      refute out =~ "UndefinedFunctionError"
    end

    test "the api refuses to boot without its secret" do
      {out, status} = run_release("prod-api", "api", [{"API_TOKEN", nil}, {"PORT", "4873"}])
      assert status != 0
      assert out =~ "API_TOKEN is required by the api component"
    end

    test "the api serves its health check" do
      port = start_release("prod-api", "api", [{"API_TOKEN", "t"}, {"PORT", "4874"}])

      try do
        assert {:ok, {{_, 200, _}, _, body}} = poll(~c"http://127.0.0.1:4874/health", 60)
        assert to_string(body) =~ ~s("status":"ok")
      after
        stop(port)
      end
    end

    test "ACTIVE_COMPONENTS narrows the full server release at runtime" do
      {out, 0} =
        run_release("prod", "demo", [{"ACTIVE_COMPONENTS", "worker"}, {"WORKER_JOB", "x"}, {"WORKER_ONCE", "1"}, {"API_TOKEN", nil}])

      assert out =~ "starting [:worker]"
    end
  end

  test "worker code calling an undeclared package fails the worker build" do
    file = Path.join(@demo, "lib/demo/worker/leak.ex")
    File.write!(file, "defmodule Demo.Worker.Leak do\n  def run, do: Jason.encode!(%{})\nend\n")

    try do
      {out, status} = mix(["release", "worker", "--overwrite"])
      assert status != 0
      assert out =~ "Demo.Worker.Leak calls Jason"
    after
      File.rm!(file)
    end
  end

  defp mix(args), do: cmd("mix", args, [])

  defp cmd(command, args, env) do
    opts = [cd: @demo, env: env, stderr_to_stdout: true]
    if @windows, do: System.cmd("cmd", ["/c", command | args], opts), else: System.cmd(command, args, opts)
  end

  defp release_dir(build, name), do: Path.join(@demo, "_build/#{build}/rel/#{name}")

  defp apps(build, name) do
    build |> release_dir(name) |> Path.join("lib") |> File.ls!() |> Enum.map(&(&1 |> String.split("-") |> hd())) |> MapSet.new()
  end

  defp modules(build, name) do
    build
    |> release_dir(name)
    |> Path.join("lib/demo-*/ebin/*.beam")
    |> Path.wildcard()
    |> Enum.map(&Path.basename(&1, ".beam"))
    |> Enum.sort()
  end

  defp bin(build, name), do: Path.join(release_dir(build, name), if(@windows, do: "bin/#{name}.bat", else: "bin/#{name}"))

  # Runs in the foreground until the release exits
  defp run_release(build, name, env) do
    task = Task.async(fn -> cmd(bin(build, name), ["start"], env) end)
    Task.await(task, 120_000)
  end

  defp start_release(build, name, env) do
    {exe, args} = if @windows, do: {System.find_executable("cmd"), ["/c", bin(build, name), "start"]}, else: {bin(build, name), ["start"]}
    env = Enum.map(env, fn {k, v} -> {String.to_charlist(k), v && String.to_charlist(v)} end)
    Port.open({:spawn_executable, exe}, [:binary, :exit_status, :stderr_to_stdout, args: args, env: env])
  end

  defp stop(port) do
    {:os_pid, pid} = Port.info(port, :os_pid)
    if @windows, do: System.cmd("taskkill", ["/PID", "#{pid}", "/T", "/F"]), else: System.cmd("kill", ["#{pid}"])
  end

  defp poll(_url, 0), do: :timeout

  defp poll(url, tries) do
    case :httpc.request(:get, {url, []}, [], []) do
      {:ok, _} = ok ->
        ok

      _ ->
        Process.sleep(1000)
        poll(url, tries - 1)
    end
  end
end
