defmodule Shop.Order do
  use Ecto.Schema

  schema "orders" do
    field :sku, :string
  end
end
