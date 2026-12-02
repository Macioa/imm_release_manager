defmodule Mix.Tasks.Imm.Release.Assemble do
  @moduledoc false
  # Runs inside the Mix process `mix imm.release` starts for one build, where
  # IMM_RELEASE_COMPONENTS has already narrowed the dependencies (imm_dep_manager).
  use Mix.Task
  alias ImmReleaseManager.{Build, Check, Components}

  @impl true
  def run([name | release_args]) do
    config = Mix.Project.config()
    components = Components.all()
    selected = Components.parse(components, System.get_env("IMM_RELEASE_COMPONENTS", ""))
    burrito = Application.get_env(:imm_release_manager, :burrito)

    Mix.ProjectStack.merge_config(
      elixirc_paths: Build.elixirc_paths(config[:elixirc_paths], components, selected),
      releases: [{String.to_atom(name), Build.release(components, selected, burrito)}],
      # `compilers: [:phoenix_live_view | ...]` may name a package this build does not have
      compilers: Enum.filter(config[:compilers] || Mix.compilers(), &Mix.Task.get("compile.#{&1}"))
    )

    Mix.Task.run("compile", [])
    check!(Check.missing_calls(Mix.Project.compile_path()))
    # The task itself, not a `release` alias that may point back here
    Mix.Tasks.Release.run([name | release_args])
  end

  defp check!([]), do: :ok
  defp check!(missing), do: Mix.raise(Check.message(missing))
end
