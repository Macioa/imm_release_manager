defmodule Shop.Format do
  @moduledoc "Shared by both APIs."
  def money(cents),
    do:
      "$#{div(cents, 100)}.#{cents |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")}"
end
