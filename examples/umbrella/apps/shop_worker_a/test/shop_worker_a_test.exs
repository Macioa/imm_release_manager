defmodule ShopWorkerATest do
  use ExUnit.Case
  doctest ShopWorkerA

  test "greets the world" do
    assert ShopWorkerA.hello() == :world
  end
end
