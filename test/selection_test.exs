defmodule ImmReleaseManager.SelectionTest do
  use ExUnit.Case, async: true
  import ExUnit.CaptureLog
  alias ImmReleaseManager.{Selection, Umbrella}

  @built [:shop_api1, :shop_web, :shop_worker_a]

  test "without ACTIVE_COMPONENTS every component of the release runs" do
    assert Selection.active(@built, %{}) == @built
    assert Selection.active(@built, %{"ACTIVE_COMPONENTS" => ""}) == @built
  end

  test "ACTIVE_COMPONENTS takes short or full names" do
    assert Selection.active(@built, %{"ACTIVE_COMPONENTS" => "api1, shop_worker_a"}) == [:shop_api1, :shop_worker_a]
  end

  test "a component the release does not hold is skipped with a warning" do
    log = capture_log(fn -> assert Selection.active([:shop_worker_a], %{"ACTIVE_COMPONENTS" => "api1,worker_a"}) == [:shop_worker_a] end)
    assert log =~ "api1 is not in this release"
  end

  test "components are the umbrella apps nothing else depends on" do
    apps = %{shop: [], shop_web: [:shop], shop_api1: [:shop], shop_worker_a: [:shop], shop_worker_b: []}
    assert Umbrella.components(apps) == [:shop_api1, :shop_web, :shop_worker_a, :shop_worker_b]
    assert Umbrella.shared(apps, [:shop_api1]) == [:shop]
    assert Umbrella.shared(apps, [:shop_worker_b]) == []
  end

  test "short names drop the prefix every umbrella app shares" do
    all = [:shop, :shop_web, :shop_api1, :shop_worker_a]
    assert Enum.map(all, &Umbrella.short_name(&1, all)) == ["shop", "web", "api1", "worker_a"]
    assert Umbrella.short_name(:billing, [:billing, :shop_web]) == "billing"
  end

  test "declared components replace the found ones, under their declared names" do
    apps = %{shop: [], shop_web: [:shop], shop_api1: [:shop], shop_worker_a: [:shop]}
    declared = [products: :shop_web, worker: :shop_worker_a]
    assert Umbrella.components(apps, declared) == [:shop_web, :shop_worker_a]
    assert Umbrella.short_name(:shop_web, Map.keys(apps), declared) == "products"
    assert Selection.matches?(:shop_web, "products", declared)
    refute Selection.matches?(:shop_web, "worker", declared)
  end

  test "a database is declared {app, db: aspects} and is a component like any other" do
    apps = %{shop: [], shop_web: [:shop], shop_auth_db: [], shop_vec_db: []}
    config = [web: :shop_web, auth_db: {:shop_auth_db, db: []}, vec_db: {:shop_vec_db, db: [:vector, :time_series]}]
    declared = Umbrella.declared(config)
    assert declared == [web: :shop_web, auth_db: :shop_auth_db, vec_db: :shop_vec_db]
    assert Umbrella.components(apps, declared) == [:shop_web, :shop_auth_db, :shop_vec_db]
    assert Selection.matches?(:shop_auth_db, "auth_db", declared)
    assert Umbrella.dbs(config) == [{:auth_db, :shop_auth_db, []}, {:vec_db, :shop_vec_db, [:vector, :time_series]}]
  end

  test "a mobile app is declared {app, mobile: targets} and is no mix component" do
    apps = %{shop: [], shop_web: [:shop]}
    config = [web: :shop_web, mobile: {:shop_mobile, mobile: [:android, :ios]}]
    assert Umbrella.declared(config) == [web: :shop_web]
    assert Umbrella.components(apps, Umbrella.declared(config)) == [:shop_web]
    assert Umbrella.mobiles(config) == [{:mobile, :shop_mobile, [:android, :ios]}]
    assert Umbrella.dbs(config) == []
  end

  test "a declared component must be an umbrella app" do
    assert_raise Mix.Error, ~r/Component api names :shop_api9/, fn -> Umbrella.components(%{shop: []}, api: :shop_api9) end
  end

  test "active? reads the release's plan and ACTIVE_COMPONENTS" do
    assert ImmReleaseManager.active?(:web, %{})
    refute ImmReleaseManager.active?(:web, %{"ACTIVE_COMPONENTS" => "worker_a"})
    assert ImmReleaseManager.active?(:shop_worker_a, %{"ACTIVE_COMPONENTS" => "worker_a"})
  end
end
