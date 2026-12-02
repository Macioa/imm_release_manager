defmodule ImmReleaseManager.ShakeTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Shake

  # Two APIs and a worker over one shared app, the way an umbrella is laid out
  defp index do
    %{
      Api1.Router => %{refs: [Shared.Format, Shared.Pricing, Plug.Router], impl_for: nil},
      Api2.Router => %{refs: [Shared.Format, Shared.Inventory], impl_for: nil},
      Worker.Job => %{refs: [Shared.Reports], impl_for: nil},
      Shared.Application => %{refs: [PubSub], impl_for: nil},
      Shared.Format => %{refs: [], impl_for: nil},
      Shared.Pricing => %{refs: [Jason], impl_for: nil},
      Shared.Inventory => %{refs: [], impl_for: nil},
      String.Chars.Shared.Inventory => %{refs: [Shared.Format], impl_for: Shared.Inventory},
      Shared.Reports => %{refs: [Totp], impl_for: nil},
      Shared.Unused => %{refs: [Heavy], impl_for: nil},
      Plug.Router => %{refs: [Mime], impl_for: nil},
      Mime => %{refs: [], impl_for: nil},
      Jason => %{refs: [Decimal], impl_for: nil},
      Jason.Encoder.Decimal => %{refs: [Decimal], impl_for: Decimal},
      Decimal => %{refs: [], impl_for: nil},
      Totp => %{refs: [], impl_for: nil},
      Heavy => %{refs: [], impl_for: nil},
      PubSub => %{refs: [], impl_for: nil}
    }
  end

  defp apps do
    shared = [
      Shared.Application,
      Shared.Format,
      Shared.Pricing,
      Shared.Inventory,
      String.Chars.Shared.Inventory,
      Shared.Reports,
      Shared.Unused
    ]

    %{
      api1: %{umbrella: true, modules: [Api1.Router], required: [:shared, :plug], shared: false, mod: nil},
      api2: %{umbrella: true, modules: [Api2.Router], required: [:shared], shared: false, mod: nil},
      worker: %{umbrella: true, modules: [Worker.Job], required: [:shared], shared: false, mod: nil},
      # The shared app requires every package any of its modules uses
      shared: %{umbrella: true, modules: shared, required: [:pubsub, :jason, :totp, :heavy], shared: true, mod: Shared.Application},
      plug: %{modules: [Plug.Router], required: [:mime], shared: false, mod: nil},
      mime: %{modules: [Mime], required: [], shared: false, mod: nil},
      jason: %{modules: [Jason, Jason.Encoder.Decimal], required: [], shared: false, mod: nil},
      decimal: %{modules: [Decimal], required: [], shared: false, mod: nil},
      totp: %{modules: [Totp], required: [], shared: false, mod: nil},
      heavy: %{modules: [Heavy], required: [], shared: false, mod: nil},
      pubsub: %{modules: [PubSub], required: [], shared: false, mod: nil}
    }
  end

  defp shared_kept(components) do
    {kept, included} = Shake.run(index(), apps(), components)
    {kept |> Enum.filter(&(&1 in apps().shared.modules)) |> Enum.sort(), included |> Enum.sort()}
  end

  test "api1 keeps the shared code it names and the packages that code uses" do
    {kept, included} = shared_kept([:api1])
    assert kept == [Shared.Application, Shared.Format, Shared.Pricing]
    assert included == [:api1, :jason, :mime, :plug, :shared]
  end

  test "api2 keeps a struct's protocol implementation with the struct, and nothing api1 needs" do
    {kept, included} = shared_kept([:api2])
    assert kept == [Shared.Application, Shared.Format, Shared.Inventory, String.Chars.Shared.Inventory]
    assert included == [:api2, :shared]
  end

  test "a worker gets only its own slice of the shared app" do
    {kept, included} = shared_kept([:worker])
    assert kept == [Shared.Application, Shared.Reports]
    assert included == [:shared, :totp, :worker]
  end

  test "a package's implementation for a struct nothing keeps does not pull its package in" do
    {kept, _} = Shake.run(index(), Map.put(apps(), :decimal, %{modules: [Decimal], required: [], shared: false, mod: nil}), [:api2])
    refute Jason.Encoder.Decimal in kept
  end

  test "code no component names is dropped, with its packages" do
    {kept, included} = shared_kept([:api1, :api2, :worker])
    refute Shared.Unused in kept
    refute :heavy in included
  end

  test "what the shared Application starts does not count, unless its child is passed as a root" do
    {_, included} = Shake.run(index(), apps(), [:worker])
    refute :pubsub in included
    {_, included} = Shake.run(index(), apps(), [:worker], [PubSub])
    assert :pubsub in included
  end

  test "a package's optional dependency counts when an umbrella app declares it, like ecto_sql's postgrex" do
    {_, included} = Shake.run(index(), apps(), [:api1])
    refute :decimal in included
    apps = update_in(apps(), [:shared, :required], &[:decimal | &1])
    {_, included} = Shake.run(index(), apps, [:api1])
    assert :decimal in included
  end

  test "Mix tasks in a package name nothing" do
    index = Map.put(index(), Mix.Tasks.Plug.Gen, %{refs: [Heavy], impl_for: nil})
    apps = update_in(apps(), [:plug, :modules], &[Mix.Tasks.Plug.Gen | &1])
    {_, included} = Shake.run(index, apps, [:api1])
    refute :heavy in included
  end

  test "roots keep modules nothing names, such as those a component's config names" do
    {kept, _} = Shake.run(index(), apps(), [:worker], [Shared.Unused])
    assert Shared.Unused in kept
  end
end
