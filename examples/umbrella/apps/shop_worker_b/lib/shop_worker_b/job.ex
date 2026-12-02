defmodule ShopWorkerB.Job do
  @moduledoc "Uses no shared code at all. WORKER_ONCE=1 stops the VM after one run."
  use GenServer

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(_), do: {:ok, nil, {:continue, :run}}

  @impl true
  def handle_continue(:run, state) do
    IO.puts("worker_b ran")
    if System.get_env("WORKER_ONCE") == "1", do: System.stop(0)
    {:noreply, state}
  end
end
