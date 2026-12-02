defmodule ShopWeb.StockController do
  use ShopWeb, :controller

  def show(conn, %{"sku" => sku}),
    do:
      json(conn, %{stock: to_string(Shop.Inventory.lookup(sku)), price: Shop.Format.money(1999)})
end
