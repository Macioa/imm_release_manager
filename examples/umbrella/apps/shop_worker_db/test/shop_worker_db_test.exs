defmodule ShopWorkerDbTest do
  use ExUnit.Case
  doctest ShopWorkerDb

  test "greets the world" do
    assert ShopWorkerDb.hello() == :world
  end
end
