defmodule ShopLedger.Entries do
  @moduledoc "Stands in for a database app's Repo"
  use Agent

  def start_link(_), do: Agent.start_link(fn -> [] end, name: __MODULE__)
end
