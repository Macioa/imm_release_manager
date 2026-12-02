defmodule Shop.Orders do
  @moduledoc "Database access, used by worker_db only."
  import Ecto.Query
  alias Shop.{Order, Repo}

  def ensure_table!,
    do: Repo.query!("CREATE TABLE IF NOT EXISTS orders (id INTEGER PRIMARY KEY, sku TEXT)")

  def create!(sku), do: Repo.insert!(%Order{sku: sku})
  def count(sku), do: Repo.aggregate(from(o in Order, where: o.sku == ^sku), :count)
end
