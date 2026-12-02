defmodule Shop.Inventory do
  @moduledoc "Used by the web api only. Its String.Chars implementation goes where it goes."
  defstruct sku: nil, count: 0

  def lookup(sku), do: %__MODULE__{sku: sku, count: 7}
end

defimpl String.Chars, for: Shop.Inventory do
  def to_string(%{sku: sku, count: count}), do: "#{sku}: #{count} in stock"
end
