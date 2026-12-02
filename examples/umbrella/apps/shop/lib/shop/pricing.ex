defmodule Shop.Pricing do
  @moduledoc "Used by api1 only. Its jason use must not reach builds without api1."
  def quote_json(sku), do: Jason.encode!(%{sku: sku, price: Shop.Format.money(1999)})
end
