defmodule Mix.Tasks.Imm.Release do
  @shortdoc "Builds the whole umbrella as one server, or only the named components"
  @moduledoc """
      mix imm.release                  # every component in one release, named `server`
      mix imm.release api1             # api1, with only the shared code and packages it uses
      mix imm.release api1 worker_a    # one release with both (`api1__worker_a`)
      mix imm.release --each           # one release per component

  With `aliases: [release: "imm.release"]` in the umbrella's mix.exs, `mix release` does
  the same (`mix release -- api1 worker_a` too).

  A component build is planned in the full build (`_build/prod`): tree shaking finds the
  shared code and the packages its code reaches. It is then compiled in its own workspace
  (`_build/imm/api1`) that holds only those, with imm_dep_manager declaring only those
  packages (IMM_DEP_PACKAGES), and released to `_build/prod-api1/rel/api1`. MIX_ENV
  defaults to prod. Other options, such as `--overwrite`, go to `mix release`.
  """
  use Mix.Task
  alias ImmReleaseManager.{Ui, Umbrella, Workspace}

  @switches [each: :boolean, overwrite: :boolean, quiet: :boolean, path: :string, version: :string]

  @impl true
  def run(args) do
    if not Mix.Project.umbrella?(), do: Mix.raise("imm.release runs at the root of an umbrella project")
    {opts, names, _invalid} = args |> Enum.reject(&(&1 == "--")) |> OptionParser.parse(switches: @switches)
    apps = Umbrella.apps()
    # UIs (apps/*_ui) are named like the rest: my_app_admin_ui is admin_ui
    all_apps = Map.keys(apps) ++ Ui.apps()
    components = Umbrella.components(apps)
    Enum.each(names, &not_mobile!/1)
    release_args = opts |> Keyword.delete(:each) |> OptionParser.to_argv()

    targets = targets(components, all_apps, names, opts[:each])
    plan_all!(targets, all_apps)
    Enum.each(targets, &build(&1, all_apps, release_args))
  end

  # One full build plans every component, so it compiles once however many there are. Each plan
  # is written as plan.next.term: component! moves it into place once its workspace matches it,
  # so a run that stops before a component leaves that component's last built plan in place.
  defp plan_all!(targets, all_apps) do
    root = File.cwd!()

    planned =
      for {:component, selected} <- targets,
          otp = Enum.reject(selected, &Ui.ui?/1),
          otp != [],
          do: {release_name(:component, selected, all_apps), otp}

    args = Enum.map_join(planned, " ", fn {name, otp} -> "#{next_plan_file(root, name)}=#{Enum.join(otp, ",")}" end)
    if planned != [], do: run!(root, "mix do deps.loadpaths --no-listeners + imm.release.plan #{args}", [{"MIX_ENV", env()}], "plan")
  end

  defp env, do: System.get_env("MIX_ENV") || "prod"
  defp plan_file(root, name), do: Path.join([root, "_build", "imm", name, "plan.term"])
  defp next_plan_file(root, name), do: Path.join([root, "_build", "imm", name, "plan.next.term"])

  defp targets(components, _all_apps, _names, true), do: Enum.map(components, &{:component, [&1]})
  defp targets(components, _all_apps, [], _each), do: [{:server, components}]
  defp targets(components, all_apps, names, _each), do: [{:component, Enum.map(names, &Umbrella.find!(components, all_apps, &1))}]

  defp build({kind, selected}, all_apps, release_args) do
    env = env()
    name = release_name(kind, selected, all_apps)
    Mix.shell().info("imm.release: #{name} with #{inspect(selected)} (MIX_ENV=#{env})")
    {uis, otp} = Enum.split_with(selected, &Ui.ui?/1)
    web? = Enum.any?(otp, &(Umbrella.short_name(&1, all_apps) == "web"))
    vars = [{"MIX_ENV", env}, {"IMM_RELEASE_COMPONENTS", Enum.join(otp, ",")}]

    case {kind, uis, otp, web?} do
      # Everything: the full build puts every UI into web, as before
      {:server, _, _, _} -> assemble!(File.cwd!(), name, release_args, vars ++ [{"IMM_RELEASE_SHAKE", "false"}])
      {:component, [_ | _], [], _} -> ssr!(uis, name, env, all_apps)
      {:component, [_ | _], _, false} -> Mix.raise(ui_without_web(selected, all_apps))
      {:component, _, _, _} -> component!(name, env, release_args, vars, uis, all_apps)
    end
  end

  # A mobile app is compiled for Android or iOS on its own, never in a mix release
  defp not_mobile!(name) do
    case Enum.find(Umbrella.mobiles(), fn {short, app, _} -> name in [Atom.to_string(short), Atom.to_string(app)] end) do
      nil ->
        :ok

      {short, _, _} ->
        Mix.raise(
          "imm.release: #{short} is a mobile app. Build it on its own for android or ios (immutable -release <env> #{short} android), never with mix release."
        )
    end
  end

  defp ui_without_web(selected, all_apps) do
    names = Enum.map_join(selected, ", ", &Umbrella.short_name(&1, all_apps))

    "imm.release: #{names}: a UI is served by web, or on its own. Without web, a release can only hold UIs. Add web, or build the UIs alone."
  end

  # UIs without web: a Node SSR server, in the same place as any other component's release
  defp ssr!(uis, name, env, all_apps) do
    path = Path.join([File.cwd!(), "_build", "#{env}-#{name}", "rel", name])
    Ui.build_ssr_release!(File.cwd!(), uis, path, Enum.map(uis, &Umbrella.short_name(&1, all_apps)))
    Mix.shell().info("imm.release: #{name}: Node SSR server at #{path}, start it with bin/#{name}")
  end

  # With web: only the selected UIs' static builds are in web's priv/static, served by Phoenix
  defp put_uis!(root, src, uis, all_apps) do
    Enum.each(Ui.apps(root), &File.rm_rf!(Path.join(src, Ui.static_dir(root, &1))))

    Enum.each(uis, fn ui ->
      Ui.build_static!(root, ui, Umbrella.short_name(ui, all_apps))
      static = Ui.static_dir(root, ui)
      File.mkdir_p!(Path.dirname(Path.join(src, static)))
      File.cp_r!(Path.join(root, static), Path.join(src, static))
    end)
  end

  # 1. The full build planned the component (plan_all!): its shared sources and the packages it reaches.
  # 2. Its workspace holds only those, and imm_dep_manager declares only those packages,
  #    so the component's build fetches and compiles nothing else.
  defp component!(name, env, release_args, vars, uis, all_apps) do
    root = File.cwd!()
    dir = Path.join([root, "_build", "imm", name])
    previous = read_plan(plan_file(root, name))
    plan = read_plan(next_plan_file(root, name))
    # A package compiles against the optional ones present (ecto_sql's Postgres adapter needs
    # postgrex), so another package set starts from a clean build
    if previous && previous.packages != plan.packages, do: File.rm_rf!(Path.join([dir, "_build", env]))
    File.rename!(next_plan_file(root, name), plan_file(root, name))
    src = Workspace.build!(root, dir, plan)
    put_uis!(root, src, uis, all_apps)

    # "," is no package: Windows drops an empty variable
    packages = if plan.packages == [], do: ",", else: Enum.join(plan.packages, ",")
    path = Path.join([root, "_build", "#{env}-#{name}", "rel", name])

    workspace_vars = [
      {"IMM_RELEASE_SHAKE", "true"},
      {"IMM_DEP_PACKAGES", packages},
      {"MIX_DEPS_PATH", Mix.Project.deps_path()},
      {"MIX_BUILD_PATH", Path.join([dir, "_build", env])}
    ]

    assemble!(src, name, ["--path", path | release_args], vars ++ workspace_vars)
  end

  defp read_plan(file), do: if(File.regular?(file), do: file |> File.read!() |> :erlang.binary_to_term())

  # Listeners such as Phoenix.CodeReloader are for development
  defp assemble!(dir, name, release_args, vars),
    do: run!(dir, Enum.join(["mix do deps.loadpaths --no-listeners + imm.release.assemble #{name}" | release_args], " "), vars, name)

  defp run!(dir, command, vars, name) do
    if Mix.shell().cmd(command, cd: dir, env: vars) != 0, do: Mix.raise("imm.release: #{name} failed")
  end

  defp release_name(:server, _selected, _all_apps), do: "server"
  defp release_name(:component, selected, all_apps), do: Enum.map_join(selected, "__", &Umbrella.short_name(&1, all_apps))
end
