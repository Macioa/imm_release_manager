defmodule ImmReleaseManager.Ui do
  @moduledoc """
  UI components: the folders in the umbrella's `apps/` whose name ends in `_ui` and that
  hold a `package.json` (Vite apps, not OTP apps). They are declared and selected like any
  other component; how they are served comes from the build:

    * with web in the build, each selected UI's static build goes into web's `priv/static`
      (its `vite.config.ts` `outDir`), and Phoenix serves it, as before
    * without web, a build may hold only UIs: it is a Node SSR release, each UI's
      `build:ssr` output with `server.js` and a `bin/<name>` start script
  """

  @doc "The UI apps of the umbrella."
  def apps(root \\ File.cwd!()) do
    root
    |> Path.join("apps/*_ui/package.json")
    |> Path.wildcard()
    |> Enum.map(&(&1 |> Path.dirname() |> Path.basename() |> String.to_atom()))
    |> Enum.sort()
  end

  def ui?(app, root \\ File.cwd!()), do: app in apps(root)

  defp dir(root, app), do: Path.join([root, "apps", Atom.to_string(app)])

  @doc "Where the UI's static build lands, relative to `root` (`apps/my_web/priv/static/ui`)."
  def static_dir(root, app) do
    config = Path.join(dir(root, app), "vite.config.ts")

    case Regex.run(~r/outDir:\s*["']([^"']+)["']/, File.read!(config)) do
      [_, out] -> out |> Path.expand(dir(root, app)) |> Path.relative_to(root)
      nil -> Mix.raise("#{app}: no build.outDir in #{config}")
    end
  end

  @doc """
  Builds the UI's static files into web, as the full build does: `pnpm run build:<name>`
  from `apps/`, where the UIs' tools are installed (`build:admin_ui` for `admin_ui`).
  """
  def build_static!(root, app, name) do
    if Mix.shell().cmd("pnpm run build:#{name}", cd: Path.join(root, "apps")) != 0,
      do: Mix.raise("#{app}: pnpm run build:#{name} failed")
  end

  @doc """
  A Node SSR release of the UIs at `path`: each UI's `build:ssr` output in its own folder,
  `server.js` and `bin/<name>` (`bin/<name>.bat` on Windows) to start it.
  """
  def build_ssr_release!(root, uis, path, names) do
    File.rm_rf!(path)
    File.mkdir_p!(Path.join(path, "bin"))

    Enum.each(Enum.zip(uis, names), fn {app, name} ->
      pnpm!(root, app, "build:ssr")
      File.cp_r!(Path.join(dir(root, app), "dist-ssr"), Path.join(path, name))
    end)

    File.cp!(server_js(), Path.join(path, "server.js"))
    write_start!(path, Path.basename(path), names)
    path
  end

  # The shared copy in this library; a release runs its own copy
  defp server_js, do: Path.join(:code.priv_dir(:imm_release_manager), "ssr/server.js")

  defp write_start!(path, release, names) do
    sh = """
    #!/bin/sh
    # Serves #{Enum.join(names, ", ")} with server-side rendering. PORT and HOST set the address.
    cd "$(dirname "$0")/.."
    export SSR_DIRS="${SSR_DIRS:-#{Enum.join(names, ":")}}"
    exec node server.js "$@"
    """

    bat = """
    @echo off
    rem Serves #{Enum.join(names, ", ")} with server-side rendering. PORT and HOST set the address.
    cd /d "%~dp0.."
    if not defined SSR_DIRS set "SSR_DIRS=#{Enum.join(names, ";")}"
    node server.js %*
    """

    File.write!(Path.join([path, "bin", release]), sh)
    File.chmod!(Path.join([path, "bin", release]), 0o755)
    File.write!(Path.join([path, "bin", "#{release}.bat"]), bat)
  end

  defp pnpm!(root, app, script) do
    if Mix.shell().cmd("pnpm run #{script}", cd: dir(root, app)) != 0, do: Mix.raise("#{app}: pnpm run #{script} failed")
  end
end
