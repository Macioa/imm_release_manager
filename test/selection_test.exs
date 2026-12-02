defmodule ImmReleaseManager.SelectionTest do
  use ExUnit.Case, async: true
  import ExUnit.CaptureLog
  import ImmReleaseManager.TestComponents
  alias ImmReleaseManager.Selection

  test "no overrides runs every default component" do
    assert Selection.active(components(), %{}) == [:core, :api, :worker]
  end

  test "the full server release name runs the defaults" do
    assert Selection.active(components(), %{"RELEASE_NAME" => "my_app"}) == [:core, :api, :worker]
  end

  test "ACTIVE_COMPONENTS runs only those, with what they require" do
    assert Selection.active(components(), %{"ACTIVE_COMPONENTS" => "worker"}) == [:core, :worker]
    assert Selection.active(components(), %{"ACTIVE_COMPONENTS" => "scheduler, api"}) == [:core, :api, :scheduler]
  end

  test "an empty ACTIVE_COMPONENTS is ignored" do
    assert Selection.active(components(), %{"ACTIVE_COMPONENTS" => ""}) == [:core, :api, :worker]
  end

  test "a component release runs only its components" do
    assert Selection.active(components(), %{"RELEASE_NAME" => "worker"}) == [:core, :worker]
    assert Selection.active(components(), %{"RELEASE_NAME" => "api__scheduler"}) == [:core, :api, :scheduler]
  end

  test "ACTIVE_COMPONENTS wins over RELEASE_NAME, within what the release holds" do
    env = %{"RELEASE_NAME" => "api__worker", "ACTIVE_COMPONENTS" => "worker"}
    assert Selection.active(components(), env) == [:core, :worker]
  end

  test "a component missing from the release is skipped with a warning" do
    env = %{"RELEASE_NAME" => "worker", "ACTIVE_COMPONENTS" => "api"}
    log = capture_log(fn -> assert Selection.active(components(), env) == [:core] end)
    assert log =~ "[:api] not built into this release"
  end

  test "an unknown component is an error" do
    assert_raise ArgumentError, ~r/unknown component "apii"/, fn ->
      Selection.active(components(), %{"ACTIVE_COMPONENTS" => "apii"})
    end
  end

  test "release names join component names" do
    assert Selection.release_name([:api, :worker]) == :api__worker
    assert Selection.release_components(components(), "api__worker") == [:core, :api, :worker]
    assert Selection.release_components(components(), "my_app") == nil
  end
end
