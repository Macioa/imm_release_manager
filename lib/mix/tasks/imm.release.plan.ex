defmodule Mix.Tasks.Imm.Release.Plan do
  @moduledoc false
  # Runs in the full build. Writes what each component build needs: its apps, the shared
  # source files and the packages its code reaches. One compile plans every component:
  #
  #     mix imm.release.plan _build/imm/api1/plan.term=my_app_api1 _build/imm/worker/plan.term=my_app_worker
  #
  # A bare `out` plans IMM_RELEASE_COMPONENTS.
  use Mix.Task
  alias ImmReleaseManager.{Index, Packages, Prune, Umbrella, Workspace}

  @impl true
  def run(targets) do
    Mix.Task.run("compile", [])
    Enum.each(targets, &(&1 |> target() |> plan!()))
  end

  defp target(arg) do
    case String.split(arg, "=", parts: 2) do
      [out, components] -> {out, atoms(components)}
      [out] -> {out, "IMM_RELEASE_COMPONENTS" |> System.fetch_env!() |> atoms()}
    end
  end

  defp atoms(names), do: names |> String.split(",") |> Enum.map(&String.to_atom/1)

  defp plan!({out, components}) do
    apps = Umbrella.apps()
    shared = Umbrella.shared(apps, components)
    dep_apps = Mix.Project.deps_paths() |> Map.keys() |> Kernel.--(Map.keys(apps))
    root = File.cwd!()

    %{index: index, kept: kept, included: included} = Prune.analyze(components, shared, dep_apps)

    # Shared files: those of the kept modules, plus what they need to compile
    defined_in = for app <- shared, module <- Index.app_modules(app), file <- Workspace.sources([module], root), do: {module, file}
    kept_files = for {module, file} <- defined_in, MapSet.member?(kept, module), do: file
    mix_tasks = Enum.flat_map(shared, &Workspace.mix_tasks(root, &1))
    files = Workspace.compile_closure(kept_files ++ mix_tasks, defined_in, root)
    sources = Map.new(shared, fn app -> {app, Enum.filter(files, &String.starts_with?(&1, "apps/#{app}/"))} end)

    # Packages: those the kept code reaches, and those the compiled files' code names
    owners = for app <- dep_apps, module <- Index.app_modules(app), into: %{}, do: {module, app}
    compiled = for {module, file} <- defined_in, file in files, ref <- index[module].refs, app = owners[ref], app != nil, do: app
    declared = Packages.names()
    needed = MapSet.union(included, MapSet.new(compiled))
    packages = declared |> Enum.filter(&MapSet.member?(needed, &1)) |> Enum.sort()

    File.mkdir_p!(Path.dirname(out))
    File.write!(out, :erlang.term_to_binary(%{components: components, shared: shared, sources: sources, packages: packages}))
    Mix.shell().info("imm.release: #{inspect(components)} reach #{length(packages)} of #{length(declared)} packages: #{inspect(packages)}")
  end
end
