defmodule Mix.Tasks.Imm.Release do
  @shortdoc "Builds the whole umbrella as one server, or only the named components"
  @moduledoc """
      mix imm.release                  # every component in one release, named `server`
      mix imm.release api1             # api1, with only the shared code and packages it uses
      mix imm.release api1 worker_a    # one release with both (`api1__worker_a`)
      mix imm.release --each           # one release per component

  With `aliases: [release: "imm.release"]` in the umbrella's mix.exs, `mix release` does
  the same (`mix release -- api1 worker_a` too).

  Each component build has its own Mix process and build directory (`_build/prod-api1`),
  because tree shaking deletes code from it. MIX_ENV defaults to prod. Other options,
  such as `--overwrite` and `--path`, go to `mix release`.
  """
  use Mix.Task
  alias ImmReleaseManager.Umbrella

  @switches [each: :boolean, overwrite: :boolean, quiet: :boolean, path: :string, version: :string]

  @impl true
  def run(args) do
    if not Mix.Project.umbrella?(), do: Mix.raise("imm.release runs at the root of an umbrella project")
    {opts, names, _invalid} = args |> Enum.reject(&(&1 == "--")) |> OptionParser.parse(switches: @switches)
    apps = Umbrella.apps()
    all_apps = Map.keys(apps)
    components = Umbrella.components(apps)
    release_args = opts |> Keyword.delete(:each) |> OptionParser.to_argv()

    targets(components, all_apps, names, opts[:each])
    |> Enum.each(&build(&1, all_apps, release_args))
  end

  defp targets(components, _all_apps, _names, true), do: Enum.map(components, &{:component, [&1]})
  defp targets(components, _all_apps, [], _each), do: [{:server, components}]
  defp targets(components, all_apps, names, _each), do: [{:component, Enum.map(names, &Umbrella.find!(components, all_apps, &1))}]

  defp build({kind, selected}, all_apps, release_args) do
    env = System.get_env("MIX_ENV") || "prod"
    name = release_name(kind, selected, all_apps)
    Mix.shell().info("imm.release: #{name} with #{inspect(selected)} (MIX_ENV=#{env})")

    vars = [{"MIX_ENV", env}, {"IMM_RELEASE_COMPONENTS", Enum.join(selected, ",")}, {"IMM_RELEASE_SHAKE", to_string(kind == :component)}]
    # Listeners such as Phoenix.CodeReloader are for development
    command = Enum.join(["mix do deps.loadpaths --no-listeners + imm.release.assemble #{name}" | release_args], " ")
    status = Mix.shell().cmd(command, env: vars ++ build_path(kind, env, name))
    if status != 0, do: Mix.raise("imm.release: #{name} failed")
  end

  defp release_name(:server, _selected, _all_apps), do: "server"
  defp release_name(:component, selected, all_apps), do: Enum.map_join(selected, "__", &Umbrella.short_name(&1, all_apps))

  # The server keeps the normal _build/<env>; a shaken build must not touch it
  defp build_path(:server, _env, _name), do: []
  defp build_path(:component, env, name), do: [{"MIX_BUILD_PATH", Path.expand("_build/#{env}-#{name}")}]
end
