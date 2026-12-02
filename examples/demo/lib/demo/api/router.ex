defmodule Demo.Api.Router do
  use Plug.Router

  plug :match
  plug :dispatch

  get "/health" do
    body = Jason.encode!(%{status: "ok", greeting: Demo.Greeting.shout("api")})
    conn |> put_resp_content_type("application/json") |> send_resp(200, body)
  end

  match _ do
    send_resp(conn, 404, "not found")
  end
end
