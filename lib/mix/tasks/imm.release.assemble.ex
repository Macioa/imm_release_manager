defmodule Mix.Tasks.Imm.Release.Assemble do
  @moduledoc false
  # Runs in the Mix process `mix imm.release` starts for one release.
  use Mix.Task
  alias ImmReleaseManager.{Plan, Prune, Umbrella}

  @impl true
  def run([name | release_args]) do
    apps = Umbrella.apps()
    selected = "IMM_RELEASE_COMPONENTS" |> System.fetch_env!() |> String.split(",") |> Enum.map(&String.to_atom/1)
    shake? = System.get_env("IMM_RELEASE_SHAKE") == "true"

    # Shaking deletes beams, so umbrella apps are always compiled fresh in a shaken build
    if shake?, do: Enum.each(Map.keys(apps), &File.rm_rf!(Path.join([Mix.Project.build_path(), "lib", Atom.to_string(&1)])))
    Mix.Task.run("compile", [])
    if shake?, do: shake(apps, selected)

    Mix.ProjectStack.merge_config(releases: [{String.to_atom(name), release(selected)}])
    # The task itself, not a `release` alias that points back here
    Mix.Tasks.Release.run([name | release_args])
  end

  defp shake(apps, selected) do
    dep_apps = Mix.Project.deps_paths() |> Map.keys() |> Kernel.--(Map.keys(apps))

    %{shared_modules_dropped: modules, packages_dropped: packages, children_dropped: children} =
      Prune.run(selected, Umbrella.shared(apps, selected), dep_apps)

    Mix.shell().info("imm.release: shaken out #{length(modules)} shared modules #{inspect(modules)}")
    Mix.shell().info("imm.release: shaken out #{length(packages)} packages #{inspect(Enum.sort(packages))}")
    Mix.shell().info("imm.release: shaken out shared Application children #{inspect(children)}")
  end

  # Components are only loaded: ImmReleaseManager starts the active ones at boot
  defp release(selected) do
    burrito = Application.get_env(:imm_release_manager, :burrito)

    [
      applications: [imm_release_manager: :permanent] ++ Enum.map(selected, &{&1, :load}),
      steps: [&Plan.clean/1, :assemble, &Plan.write/1] ++ if(burrito, do: [Function.capture(Burrito, :wrap, 1)], else: []),
      imm_release_manager: selected
    ] ++ if(burrito, do: [burrito: burrito], else: [])
  end
end
