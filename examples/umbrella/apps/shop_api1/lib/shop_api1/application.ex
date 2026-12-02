defmodule ShopApi1.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Bandit,
       plug: ShopApi1.Router, port: String.to_integer(System.get_env("API1_PORT", "4100"))}
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ShopApi1.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
