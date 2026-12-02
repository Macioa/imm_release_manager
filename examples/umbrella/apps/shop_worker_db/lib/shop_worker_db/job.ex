defmodule ShopWorkerDb.Job do
  @moduledoc "Records WORKER_JOB as an order at boot. WORKER_ONCE=1 stops the VM after."
  use GenServer

  def start_link(_),
    do: GenServer.start_link(__MODULE__, System.get_env("WORKER_JOB"), name: __MODULE__)

  @impl true
  def init(job), do: {:ok, job, {:continue, :run}}

  @impl true
  def handle_continue(:run, nil), do: {:noreply, nil}

  def handle_continue(:run, sku) do
    Shop.Orders.ensure_table!()
    Shop.Orders.create!(sku)
    IO.puts("worker_db: #{Shop.Orders.count(sku)} orders for #{sku}")
    if System.get_env("WORKER_ONCE") == "1", do: System.stop(0)
    {:noreply, sku}
  end
end
