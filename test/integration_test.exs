defmodule ImmReleaseManager.IntegrationTest do
  @moduledoc """
  Builds and runs real releases of examples/umbrella: a Phoenix API (web), a Plug API (api1)
  and three workers over one shared app (shop), whose Application starts a Repo, PubSub and
  DNSCluster. Slow: `mix test --only integration`.
  """
  use ExUnit.Case, async: false
  @moduletag :integration

  @root Path.expand("../examples/umbrella", __DIR__)
  @windows match?({:win32, _}, :os.type())
  @phoenix ~w(phoenix phoenix_template websock_adapter)
  @http ~w(bandit plug thousand_island mime)
  @database ~w(ecto ecto_sql ecto_sqlite3 exqlite db_connection)
  @core_children ~w(phoenix_pubsub dns_cluster)

  setup_all do
    {_, 0} = mix(["deps.get"])

    Enum.each(
      [["api1"], ["--", "web"], ["worker_a"], ["worker_b"], ["worker_db"], []],
      &({_, 0} = mix(["release" | &1] ++ ["--overwrite"]))
    )

    :ok
  end

  describe "tree shaking" do
    test "api1 holds only the shared code it uses, and no Phoenix" do
      assert shared_modules("api1") == ~w(Shop.Application Shop.Format Shop.Pricing)
      assert none?(packages("api1"), @phoenix ++ @database ++ @core_children ++ ["nimble_totp"])
      assert "jason" in packages("api1")
    end

    test "web holds its shared code and a protocol implementation for a struct it keeps" do
      assert shared_modules("web") == ~w(Shop.Application Shop.Format Shop.Inventory String.Chars.Shop.Inventory)
      refute "nimble_totp" in packages("web")
      assert none?(packages("web"), @database ++ ["dns_cluster"])
      assert "phoenix_pubsub" in packages("web")
    end

    test "worker_a holds its slice of the shared code and no web packages" do
      assert shared_modules("worker_a") == ~w(Shop.Application Shop.Reports)
      assert none?(packages("worker_a"), @phoenix ++ @http ++ @database ++ @core_children ++ ["jason"])
      assert "nimble_totp" in packages("worker_a")
    end

    test "worker_db holds the Repo and the database packages, and none of the core's other children" do
      assert shared_modules("worker_db") == ~w(Shop.Application Shop.Order Shop.Orders Shop.Repo)
      assert MapSet.subset?(MapSet.new(@database), MapSet.new(packages("worker_db")))
      assert none?(packages("worker_db"), @phoenix ++ @http ++ @core_children)
    end

    test "worker_b, which uses no shared code, holds no shared app" do
      assert user_packages("worker_b") == ["imm_release_manager", "shop_worker_b"]
    end

    test "the server holds everything" do
      assert MapSet.subset?(MapSet.new(@phoenix ++ @http ++ ["jason", "nimble_totp"]), MapSet.new(packages("server")))
      assert "Shop.Unused" in shared_modules("server")
    end
  end

  describe "running" do
    test "worker_a boots without the web's secrets and runs its job" do
      {out, 0} = run("worker_a", [{"WORKER_JOB", "order"}, {"WORKER_ONCE", "1"}, {"SECRET_KEY_BASE", nil}])
      assert out =~ "starting [:shop_worker_a]"
      assert out =~ "worker_a: order ["
    end

    test "worker_db starts the shared Repo and writes through it" do
      db = Path.join(System.tmp_dir!(), "imm_release_#{System.unique_integer([:positive])}.db")
      {out, 0} = run("worker_db", [{"WORKER_JOB", "sku-1"}, {"WORKER_ONCE", "1"}, {"DATABASE_PATH", db}, {"SECRET_KEY_BASE", nil}])
      assert out =~ "worker_db: 1 orders for sku-1"
    end

    test "worker_b boots" do
      {out, 0} = run("worker_b", [{"WORKER_ONCE", "1"}])
      assert out =~ "worker_b ran"
    end

    test "api1 serves with its shaken shared code" do
      assert serve("api1", [{"API1_PORT", "4911"}], ~c"http://localhost:4911/quote/x") =~ ~s("price":"$19.99")
    end

    test "web serves with its shaken shared code" do
      env = [{"PORT", "4912"}, {"PHX_SERVER", "true"}, {"SECRET_KEY_BASE", String.duplicate("k", 64)}]
      assert serve("web", env, ~c"http://localhost:4912/api/stock/x") =~ "x: 7 in stock"
    end

    test "ACTIVE_COMPONENTS runs part of the server release" do
      env = [{"ACTIVE_COMPONENTS", "worker_a,worker_b"}, {"WORKER_JOB", "s"}, {"WORKER_ONCE", "1"}, {"SECRET_KEY_BASE", nil}]
      {out, 0} = run("server", env)
      assert out =~ "starting [:shop_worker_a, :shop_worker_b]"
    end
  end

  @otp ~w(asn1 compiler crypto eex elixir iex kernel logger public_key runtime_tools sasl ssl stdlib)

  defp mix(args), do: cmd("mix", args, [])

  defp cmd(command, args, env) do
    opts = [cd: @root, env: env, stderr_to_stdout: true]
    if @windows, do: System.cmd("cmd", ["/c", command | args], opts), else: System.cmd(command, args, opts)
  end

  defp release_dir("server"), do: Path.join(@root, "_build/prod/rel/server")
  defp release_dir(name), do: Path.join(@root, "_build/prod-#{name}/rel/#{name}")

  defp packages(name), do: name |> release_dir() |> Path.join("lib") |> File.ls!() |> Enum.map(&(&1 |> String.split("-") |> hd()))
  defp user_packages(name), do: name |> packages() |> Kernel.--(@otp) |> Enum.sort()

  defp shared_modules(name) do
    name
    |> release_dir()
    |> Path.join("lib/shop-*/ebin/*.beam")
    |> Path.wildcard()
    |> Enum.map(&(&1 |> Path.basename(".beam") |> String.replace_prefix("Elixir.", "")))
    |> Enum.sort()
  end

  defp none?(have, unwanted), do: Enum.all?(unwanted, &(&1 not in have))

  defp bin(name), do: Path.join(release_dir(name), if(@windows, do: "bin/#{name}.bat", else: "bin/#{name}"))

  defp run(name, env), do: cmd(bin(name), ["start"], env)

  defp serve(name, env, url) do
    {exe, args} = if @windows, do: {System.find_executable("cmd"), ["/c", bin(name), "start"]}, else: {bin(name), ["start"]}
    env = Enum.map(env, fn {k, v} -> {String.to_charlist(k), String.to_charlist(v)} end)
    port = Port.open({:spawn_executable, exe}, [:binary, :exit_status, :stderr_to_stdout, args: args, env: env])

    try do
      {:ok, {{_, 200, _}, _, body}} = poll(url, 60)
      to_string(body)
    after
      stop(port)
    end
  end

  # The release script starts the VM as a child: stop the whole tree
  defp stop(port) do
    {:os_pid, pid} = Port.info(port, :os_pid)
    if @windows, do: System.cmd("taskkill", ["/PID", "#{pid}", "/T", "/F"]), else: System.cmd("pkill", ["-P", "#{pid}"])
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
