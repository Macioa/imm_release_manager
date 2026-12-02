defmodule ImmReleaseManager.BuildTest do
  use ExUnit.Case, async: true
  import ImmReleaseManager.TestComponents
  alias ImmReleaseManager.Build

  describe "target" do
    test "no names is the full server with every component" do
      assert Build.target(components(), []) == {nil, [:core, :api, :worker, :scheduler]}
    end

    test "names give a component release with what they require" do
      assert Build.target(components(), [:worker]) == {:worker, [:core, :worker]}
      assert Build.target(components(), [:api, :worker]) == {:api__worker, [:core, :api, :worker]}
    end
  end

  describe "release" do
    test "loads the selected components' dependencies and nothing else" do
      release = Build.release(components(), [:core, :worker], nil)
      assert release[:applications] == [imm_release_manager: :permanent, jason: :load, req: :load]
      assert release[:steps] == [:assemble]
      refute Keyword.has_key?(release, :burrito)
    end

    test "burrito config adds the wrap step and targets" do
      targets = [targets: [linux: [os: :linux, cpu: :x86_64]]]
      release = Build.release(components(), [:api, :worker], targets)
      assert [:assemble, wrap] = release[:steps]
      assert Function.info(wrap)[:module] == Burrito
      assert release[:burrito] == targets
    end

    test "a single component's burrito options override the global ones" do
      own = [targets: [arm: [os: :linux, cpu: :aarch64]]]
      components = put_in(components()[:worker][:burrito], own)
      assert Build.release(components, [:worker], targets: [linux: []])[:burrito] == own
    end
  end

  describe "elixirc_paths" do
    @tag :tmp_dir
    test "drops sources of components left out and keeps shared ones", %{tmp_dir: dir} do
      File.cd!(dir, fn ->
        files = ~w(lib/app.ex lib/app/core/repo.ex lib/app/worker/job.ex lib/app_web/router.ex lib/app/scheduler/tick.ex)

        Enum.each(files, fn file ->
          File.mkdir_p!(Path.dirname(file))
          File.write!(file, "")
        end)

        assert Enum.sort(Build.elixirc_paths(["lib"], components(), [:core, :worker])) ==
                 ~w(lib/app.ex lib/app/core/repo.ex lib/app/worker/job.ex)
      end)
    end

    test "the full server compiles the paths unchanged" do
      assert Build.elixirc_paths(["lib"], components(), [:core, :api, :worker, :scheduler]) == ["lib"]
    end
  end
end
