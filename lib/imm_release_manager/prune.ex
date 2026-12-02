defmodule ImmReleaseManager.Prune do
  @moduledoc """
  Applies tree shaking to a component build. From the build directory it deletes the
  shared modules and the packages the components never reach, and rewrites each shared
  app's .app to match, so the release cannot hold them.
  """
  alias ImmReleaseManager.{Index, Shake}

  @doc "Returns `%{shared_modules_dropped: [module], packages_dropped: [app]}`."
  def run(components, shared, dep_apps) do
    all = components ++ shared ++ dep_apps
    apps = Index.apps(all, shared)
    index = Index.modules(all)
    # This library starts the components, so it is in every release
    {kept, included} = Shake.run(index, apps, [:imm_release_manager | components], config_refs(components, apps))

    dropped_modules = for app <- shared, module <- apps[app].modules, not MapSet.member?(kept, module), do: {app, module}
    dropped_packages = Enum.reject(dep_apps, &MapSet.member?(included, &1))

    Enum.each(dropped_modules, fn {app, module} -> File.rm!(Path.join(ebin(app), "#{module}.beam")) end)
    Enum.each(shared, &rewrite_app_file(&1, Enum.filter(apps[&1].modules, fn m -> MapSet.member?(kept, m) end), dropped_packages))
    # Also packages left in the build directory by an older dependency list
    stale = for dir <- File.ls!(lib_dir()), String.to_atom(dir) not in all, do: String.to_atom(dir)
    Enum.each(dropped_packages ++ stale, &File.rm_rf!(Path.join(lib_dir(), Atom.to_string(&1))))

    %{shared_modules_dropped: Enum.map(dropped_modules, &elem(&1, 1)), packages_dropped: dropped_packages}
  end

  # `config :shop_web, ..., render_errors: [formats: [json: Shop.ErrorJSON]]`: shared modules
  # a component's config names are kept
  defp config_refs(components, apps) do
    named = components |> Enum.flat_map(&Application.get_all_env/1) |> atoms() |> MapSet.new()
    for {_app, %{shared: true, modules: modules}} <- apps, module <- modules, MapSet.member?(named, module), do: module
  end

  defp atoms(atom) when is_atom(atom), do: [atom]
  defp atoms(term) when is_tuple(term), do: term |> Tuple.to_list() |> atoms()
  defp atoms([head | tail]), do: atoms(head) ++ atoms(tail)
  defp atoms(%{} = map), do: map |> Map.to_list() |> atoms()
  defp atoms(_), do: []

  defp lib_dir, do: Path.join(Mix.Project.build_path(), "lib")
  defp ebin(app), do: Path.join([lib_dir(), Atom.to_string(app), "ebin"])

  defp rewrite_app_file(app, modules, dropped_packages) do
    path = Path.join(ebin(app), "#{app}.app")
    {:ok, [{:application, ^app, props}]} = :file.consult(path)
    props = props |> Keyword.put(:modules, modules) |> Keyword.update!(:applications, &(&1 -- dropped_packages))
    File.write!(path, :io_lib.format(~c"~p.~n", [{:application, app, props}]))
  end
end
