defmodule ShopWorkerBTest do
  use ExUnit.Case
  doctest ShopWorkerB

  test "greets the world" do
    assert ShopWorkerB.hello() == :world
  end
end
