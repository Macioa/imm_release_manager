defmodule ImmReleaseManager.Packages do
  @moduledoc """
  The app's packages, from `config :imm_dep_manager, packages:`. Either one list, or grouped
  by app, which says which app declares each package:

      packages: [my_app: [{:ecto_sql, "~> 3.13"}], my_app_web: [{:phoenix, "~> 1.8"}]]

  A package's optional integration (Plug naming Phoenix) only brings that package into a
  component's build when an app in the build declares it, so grouping keeps it exact.
  """

  # Options a dependency can carry: {:app, github: ...} is one package, not a group
  @dep_options ~w(git github path branch tag ref submodules sparse depth only runtime override optional app env compile manager system_env targets hex repo organization)a

  def config, do: Application.get_env(:imm_dep_manager, :packages, [])

  @doc "Every package's name, once."
  def names(packages \\ config()), do: packages |> flat() |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

  @doc "`%{app => [package name]}` when grouped by app, nil for one list."
  def by_app(packages \\ config()) do
    if grouped?(packages), do: Map.new(packages, fn {app, deps} -> {app, Enum.map(deps, &elem(&1, 0))} end)
  end

  defp flat(packages), do: if(grouped?(packages), do: Enum.flat_map(packages, &elem(&1, 1)), else: packages)

  def grouped?([_ | _] = packages), do: Enum.all?(packages, &group?/1)
  def grouped?(_), do: false

  defp group?({app, [_ | _] = deps}) when is_atom(app),
    do: Enum.all?(deps, &(is_tuple(&1) and tuple_size(&1) in [2, 3] and elem(&1, 0) not in @dep_options))

  defp group?(_), do: false
end
