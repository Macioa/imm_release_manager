defmodule ShopWorkerA.Job do
  @moduledoc "Signs WORKER_JOB at boot. WORKER_ONCE=1 stops the VM after."
  use GenServer

  def start_link(_),
    do: GenServer.start_link(__MODULE__, System.get_env("WORKER_JOB"), name: __MODULE__)

  @impl true
  def init(job), do: {:ok, job, {:continue, :run}}

  @impl true
  def handle_continue(:run, nil), do: {:noreply, nil}

  def handle_continue(:run, job) do
    IO.puts("worker_a: #{Shop.Reports.signed(job)}")
    if System.get_env("WORKER_ONCE") == "1", do: System.stop(0)
    {:noreply, job}
  end
end
