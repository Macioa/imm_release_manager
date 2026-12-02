defmodule Demo.Worker.Runner do
  @moduledoc """
  Processes WORKER_JOB once at boot. With WORKER_ONCE=1 the VM then stops,
  like a cloud job that runs and exits.
  """
  use GenServer

  def start_link(_),
    do: GenServer.start_link(__MODULE__, System.get_env("WORKER_JOB"), name: __MODULE__)

  @impl true
  def init(job), do: {:ok, job, {:continue, :process}}

  @impl true
  def handle_continue(:process, nil), do: {:noreply, nil}

  def handle_continue(:process, job) do
    IO.puts("worker processed: #{Demo.Greeting.shout(job)}")
    if System.get_env("WORKER_ONCE") == "1", do: System.stop(0)
    {:noreply, job}
  end
end
