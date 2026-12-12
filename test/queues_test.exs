defmodule ImmReleaseManager.QueuesTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.{Children, Queues}

  @apps %{
    shop: [],
    shop_web: [:shop, :shop_orders_queue],
    shop_orders_queue: [:shop],
    shop_order_worker: [:shop, :shop_orders_queue],
    shop_events_pubsub: [:shop],
    shop_api1: [:shop]
  }

  test "a channel's app is the umbrella app named after its id" do
    assert Queues.app_for("orders", Map.keys(@apps)) == :shop_orders_queue
    assert Queues.app_for("events", Map.keys(@apps)) == :shop_events_pubsub
    assert Queues.app_for("missing", Map.keys(@apps)) == nil
  end

  test "the release holding the queue component owns it; every release including it publishes" do
    releases = [{"web", [:shop_web]}, {"queue", [:shop_orders_queue]}, {"worker", [:shop_order_worker]}]
    ownership = Queues.ownership(@apps, releases, ["orders", "events", "missing"])
    assert ownership["orders"] == %{app: :shop_orders_queue, owner: "queue", publishers: ["web", "queue", "worker"]}
    assert ownership["events"] == %{app: :shop_events_pubsub, owner: nil, publishers: []}
    assert ownership["missing"] == %{app: nil, owner: nil, publishers: []}
  end

  test "without the queue component in any release, the first release including its app owns it" do
    releases = [{"api", [:shop_api1]}, {"worker", [:shop_order_worker]}, {"web", [:shop_web]}]

    assert Queues.ownership(@apps, releases, ["orders"])["orders"] == %{
             app: :shop_orders_queue,
             owner: "worker",
             publishers: ["worker", "web"]
           }
  end

  test "by default each found component is its own release" do
    # A queue app other apps depend on is shared, not found: the first release including it owns it
    ownership = Queues.ownership(@apps, nil, ["orders"])
    assert ownership["orders"].owner == "order_worker"
    assert ownership["orders"].publishers == ["order_worker", "web"]
  end

  test "function_workers: workers of channels not on :server" do
    channels = [
      [id: "orders", type: :queue, handler: :sqs, workers: [Shop.OrderWorker]],
      [id: "emails", type: :queue, handler: :sqs, workers: [[module: Shop.EmailWorker, id: "email"]]],
      [id: "events", type: :pub_sub, handler: :google_pubsub, workers: [Shop.EventWorker]]
    ]

    assert Queues.function_workers(channels, Queues.process_on(orders: :lambda, emails: :server, events: :cloud_run)) ==
             [Shop.OrderWorker, Shop.EventWorker]

    assert Queues.function_workers(channels, Queues.process_on([])) == []
  end

  test "platforms: the functions of the workers a release holds" do
    channels = [
      [id: "orders", type: :queue, workers: [Shop.OrderWorker]],
      [id: "emails", type: :queue, workers: [[module: Shop.EmailWorker, id: "email"]]]
    ]

    process_on = Queues.process_on(orders: :lambda, emails: :cloud_run)
    assert Queues.platforms([Shop.EmailWorker, Shop.Web], channels, process_on) == [:cloud_run]
    assert Queues.platforms([Shop.Web], channels, process_on) == []
    assert Queues.platforms([Shop.EmailWorker], channels, %{}) == []
  end

  defmodule Compiled do
    def packages(platforms), do: [:req | platforms]
  end

  test "packages: what imm_queue asks for, nothing from one that can't tell" do
    assert Queues.packages([], Compiled) == [:req]
    assert Queues.packages([], Not.Loaded) == []
  end

  test "a shared app's children lose a function channel's consumers, and keep the rest" do
    children = [Shop.Repo, {Shop.OrderWorker, []}, %{id: :x, start: {Shop.EventWorker, :start_link, []}}, ImmQueue]
    assert Children.drop(children, [Shop.OrderWorker, Shop.EventWorker]) == [Shop.Repo, ImmQueue]
    assert Children.drop(children, []) == children
  end
end
