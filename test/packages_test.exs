defmodule ImmReleaseManager.PackagesTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Packages

  @grouped [shop: [{:ecto_sql, "~> 3.13"}, {:jason, "~> 1.4"}], shop_web: [{:phoenix, "~> 1.8"}, {:jason, "~> 1.2"}]]
  @flat [{:ecto_sql, "~> 3.13"}, {:phoenix, "~> 1.8"}, {:my_lib, path: "../my_lib"}]

  test "packages grouped by app say which app declares each one" do
    assert Packages.by_app(@grouped) == %{shop: [:ecto_sql, :jason], shop_web: [:phoenix, :jason]}
    assert Packages.names(@grouped) == [:ecto_sql, :jason, :phoenix]
  end

  test "one list is not grouped, even with a package given only by options" do
    assert Packages.by_app(@flat) == nil
    assert Packages.names(@flat) == [:ecto_sql, :phoenix, :my_lib]
  end
end
