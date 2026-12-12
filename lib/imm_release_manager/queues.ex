defmodule ImmReleaseManager.Queues do
  @moduledoc """
  imm_queue channels and the releases that hold them.

  A channel's app is the umbrella app named `<prefix>_<id>_queue`, `_pubsub` or `_logstream`
  (`shop_orders_queue` for `id: "orders"`). A release includes the app when one of its
  components is the app or needs it. That release may publish to the channel. The owner,
  which creates the channel's cloud resources, is the release whose component is the app
  itself, or else the first release that includes it.

  `process_on` (`config :imm_queue, process_on: [orders: :lambda]`) moves a channel's
  consumers to a function. imm_queue then skips them at boot; `function_workers/1` gives
  their worker modules so a build drops any of them a shared app lists as its own child.
  """
  alias ImmReleaseManager.Umbrella

  @suffixes ~w(queue pubsub logstream)

  @doc "`config :imm_queue, queues_and_streams:`, `[]` when not set."
  def channels, do: Application.get_env(:imm_queue, :queues_and_streams, [])

  @doc "`config :imm_queue, process_on:` as `%{\"orders\" => :lambda}`. Unlisted channels run on `:server`."
  def process_on(entries \\ Application.get_env(:imm_queue, :process_on, [])),
    do: Map.new(entries, fn {id, where} -> {to_string(id), where} end)

  @doc "The channel's umbrella app, or nil: `app_for(\"orders\", [:shop, :shop_orders_queue])` is `:shop_orders_queue`."
  def app_for(id, all_apps), do: Enum.find(all_apps, &queue_app?(Atom.to_string(&1), id))

  defp queue_app?(name, id), do: Enum.any?(@suffixes, &String.ends_with?(name, "_#{id}_#{&1}"))

  @doc """
  Each channel's app, owner and publishers:
  `%{"orders" => %{app: :shop_orders_queue, owner: "orders_queue", publishers: ["orders_queue", "web"]}}`.

  `releases` is `[{name, [component app]}]`, by default each component alone under its
  short name. `owner` is nil, and `publishers` empty, when no release includes the app.
  """
  def ownership(apps \\ Umbrella.apps(), releases \\ nil, ids \\ Enum.map(channels(), &to_string(&1[:id]))) do
    releases = releases || default_releases(apps)
    Map.new(ids, fn id -> {id, owned(apps, releases, app_for(id, Map.keys(apps)))} end)
  end

  defp owned(_apps, _releases, nil), do: %{app: nil, owner: nil, publishers: []}

  defp owned(apps, releases, app) do
    publishers = for {name, components} <- releases, app in (components ++ Umbrella.shared(apps, components)), do: name
    holder = Enum.find_value(releases, fn {name, components} -> if app in components, do: name end)
    %{app: app, owner: holder || List.first(publishers), publishers: publishers}
  end

  @doc "Each component alone, under its short name."
  def default_releases(apps) do
    all = Map.keys(apps)
    apps |> Umbrella.components() |> Enum.map(&{Umbrella.short_name(&1, all), [&1]})
  end

  @doc "The worker modules of channels whose `process_on` is not `:server`."
  def function_workers(channels \\ channels(), process_on \\ process_on()) do
    for channel <- channels,
        Map.get(process_on, to_string(channel[:id]), :server) != :server,
        worker <- List.wrap(channel[:workers]),
        do: worker_module(worker)
  end

  @doc "The function platforms of the workers among `modules`: `[:cloud_run]`."
  def platforms(modules, channels \\ channels(), process_on \\ process_on()) do
    for(
      channel <- channels,
      platform = Map.get(process_on, to_string(channel[:id]), :server),
      platform != :server,
      Enum.any?(List.wrap(channel[:workers]), &(worker_module(&1) in modules)),
      uniq: true,
      do: platform
    )
  end

  @doc """
  The optional packages imm_queue needs in a release holding `modules`: its handlers', and those of
  the functions its workers run as (an HTTP server on Cloud Run). `[]` for an imm_queue that can't tell.
  """
  def packages(modules, compiled \\ ImmQueue.Compiled) do
    if Code.ensure_loaded?(compiled) and function_exported?(compiled, :packages, 1),
      do: compiled.packages(platforms(modules)),
      else: []
  end

  defp worker_module(module) when is_atom(module), do: module
  defp worker_module(opts) when is_list(opts), do: opts[:module]
end
