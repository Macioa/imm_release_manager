defmodule ImmReleaseManager do
  @moduledoc """
  Every umbrella app is a component, except the shared ones other apps depend on.
  `mix release` builds them all as one server; `mix release api1 worker_a` builds a
  release with only those components and only the shared code and packages they use.
  """
  alias ImmReleaseManager.{Plan, Selection}

  @doc """
  True when the component runs here. Use it in `config/runtime.exs` around settings only
  that component needs, such as an endpoint's SECRET_KEY_BASE.
  """
  def active?(name, env \\ System.get_env()) do
    case Plan.read(env) do
      nil -> mix_active?(name, env["ACTIVE_COMPONENTS"])
      %{built: built} -> built |> Selection.active(env) |> Enum.any?(&Selection.matches?(&1, name))
    end
  end

  # Under Mix every app runs, unless ACTIVE_COMPONENTS names others
  defp mix_active?(_name, blank) when blank in [nil, ""], do: true

  defp mix_active?(name, names),
    do: names |> String.split([",", " "], trim: true) |> Enum.any?(&(Selection.matches?(name, &1) or to_string(name) == &1))

  @doc """
  The declared databases, `{name, app, aspects}`. With an aspect, only those that have
  it: `dbs(:vector)`. Queues and adapters find their database here.
  """
  def dbs(aspect \\ nil)
  def dbs(nil), do: ImmReleaseManager.Umbrella.dbs()
  def dbs(aspect), do: Enum.filter(dbs(), fn {_, _, aspects} -> aspect in aspects end)
end
