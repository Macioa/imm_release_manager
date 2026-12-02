defmodule Mix.Tasks.Imm.Release do
  @shortdoc "Builds the full server release, or a release of only the named components"
  @moduledoc """
  Builds releases from the components in `config :imm_release_manager`.

      mix imm.release                  # full server: every component, named after the app
      mix imm.release worker           # only the worker, its code and its dependencies
      mix imm.release api worker       # one release with both (`api__worker`)
      mix imm.release --each           # one release per component

  With `aliases: [release: "imm.release"]` in mix.exs, `mix release` does the same.
  `mix release -- api worker` is accepted too.

  Each component build runs in its own Mix process and build directory
  (`_build/prod-worker`), so packages and code of the other components are never
  compiled into it. MIX_ENV defaults to prod. Other options, such as
  `--overwrite` and `--path`, go to `mix release`.
  """
  use Mix.Task
  alias ImmReleaseManager.{Build, Components}

  @switches [each: :boolean, overwrite: :boolean, quiet: :boolean, path: :string, version: :string]

  @impl true
  def run(args) do
    Mix.Project.get!()
    # `mix release -- api --overwrite`: after `--`, OptionParser would read every word as a name
    {opts, names, _invalid} = args |> Enum.reject(&(&1 == "--")) |> OptionParser.parse(switches: @switches)
    components = Components.all()
    release_args = opts |> Keyword.delete(:each) |> OptionParser.to_argv()

    components
    |> targets(names, opts[:each])
    |> Enum.each(&build(components, &1, release_args))
  end

  defp targets(components, _names, true), do: Enum.map(Components.names(components), &[&1])
  defp targets(components, names, _each), do: [Enum.map(names, &(components |> Components.parse(&1) |> hd()))]

  defp build(components, names, release_args) do
    app = Mix.Project.config()[:app]
    {name, selected} = Build.target(components, names)
    env = System.get_env("MIX_ENV") || "prod"
    Mix.shell().info("imm.release: #{name || app} with #{inspect(selected)} (MIX_ENV=#{env})")

    # Listeners such as Phoenix.CodeReloader serve development, and a build without
    # that component does not have their package
    status =
      Mix.shell().cmd(Enum.join(["mix do deps.loadpaths --no-listeners + imm.release.assemble #{name || app}" | release_args], " "),
        env: [{"MIX_ENV", env}, {"IMM_RELEASE_COMPONENTS", Enum.join(selected, ",")}] ++ build_path(env, name)
      )

    if status != 0, do: Mix.raise("imm.release: #{name || app} failed")
  end

  # The full server keeps the normal _build/<env>
  defp build_path(_env, nil), do: []
  defp build_path(env, name), do: [{"MIX_BUILD_PATH", Path.expand("_build/#{env}-#{name}")}]
end
