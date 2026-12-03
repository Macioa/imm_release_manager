defmodule ImmReleaseManager.Workspace do
  @moduledoc """
  A component's build workspace (`_build/imm/<name>/src`): the umbrella with only what the
  component reaches. Its own apps, the shared source files its code reaches, the root
  mix.exs and config. Packages come through imm_dep_manager, which declares only those
  named in IMM_DEP_PACKAGES, so nothing the component doesn't reach is fetched or compiled.
  """

  @app_files ~w(mix.exs .formatter.exs priv)

  @doc "Writes the workspace for the plan. Returns its source directory."
  def build!(root, dir, %{components: components, shared: shared, sources: sources}) do
    src = Path.join(dir, "src")
    File.rm_rf!(src)
    File.mkdir_p!(src)

    copy!(root, src, ["mix.lock", ".formatter.exs", "config"])
    write_root_mix!(root, src, components ++ shared)
    Enum.each(components, &copy_app!(root, src, &1, :all))
    Enum.each(shared, &copy_app!(root, src, &1, Map.get(sources, &1, [])))
    src
  end

  defp copy!(root, src, paths) do
    for path <- paths, File.exists?(Path.join(root, path)), do: copy_one!(Path.join(root, path), Path.join(src, path))
  end

  defp copy_one!(from, to) do
    File.mkdir_p!(Path.dirname(to))
    File.cp_r!(from, to)
  end

  # A component's apps whole; a shared app's kept source files only
  defp copy_app!(root, src, app, files) do
    rel = Path.join("apps", Atom.to_string(app))
    copy!(root, src, Enum.map(@app_files, &Path.join(rel, &1)))
    files = if files == :all, do: [Path.join(rel, "lib")], else: files
    copy!(root, src, files)
    rewrite_path_deps!(Path.join(root, rel), Path.join([src, rel, "mix.exs"]))
  end

  # Only the apps in the build; path dependencies stay pointed at the original sources
  defp write_root_mix!(root, src, apps) do
    target = Path.join(src, "mix.exs")
    content = File.read!(Path.join(root, "mix.exs"))
    content = Regex.replace(~r/\bapps: \[[^\]]*\]/, content, "apps: #{inspect(apps)}")
    File.write!(target, content)
    rewrite_path_deps!(root, target)
  end

  @doc "`path: \"../lib\"` becomes the absolute path it meant in `from`."
  def rewrite_path_deps!(from, file) do
    content = File.read!(file)
    File.write!(file, Regex.replace(~r/\bpath: "([^"]+)"/, content, fn _, path -> "path: #{inspect(Path.expand(path, from))}" end))
  end

  @doc "Source files of the modules, relative to `root`."
  def sources(modules, root) do
    modules
    |> Enum.flat_map(&source/1)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.uniq()
  end

  defp source(module) do
    case :beam_lib.chunks(:code.which(module), [:compile_info]) do
      {:ok, {_, [compile_info: info]}} -> [to_string(info[:source])]
      _ -> []
    end
  end

  @doc """
  Files needed to compile `files`: those that define a module the files mention
  (`use AuthWeb, :controller`, `import`, aliases, structs), through every level.
  `defined_in` maps each module to its file. Compile-time-only modules (macros, `use`
  targets) never appear in compiled code, so they are found in the source.
  """
  def compile_closure(files, defined_in, root) do
    by_module = Map.new(defined_in)
    closure(files, by_module, root, MapSet.new())
  end

  defp closure([], _by_module, _root, seen), do: MapSet.to_list(seen)

  defp closure([file | rest], by_module, root, seen) do
    if MapSet.member?(seen, file) do
      closure(rest, by_module, root, seen)
    else
      found = root |> Path.join(file) |> mentioned() |> Enum.flat_map(&List.wrap(by_module[&1]))
      closure(found ++ rest, by_module, root, MapSet.put(seen, file))
    end
  end

  @doc "Every module a source file names, as written (`AuthWeb.Accounts.{Account, User}` included)."
  def mentioned(path) do
    {_, found} =
      path
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {{:., _, [{:__aliases__, _, base}, :{}]}, _, items} = node, acc ->
          {node, Enum.flat_map(items, &nested(base, &1)) ++ [Module.concat(base) | acc]}

        {:__aliases__, _, parts} = node, acc when is_list(parts) ->
          {node, if(Enum.all?(parts, &is_atom/1), do: [Module.concat(parts) | acc], else: acc)}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(found)
  end

  defp nested(base, {:__aliases__, _, parts}) when is_list(parts), do: [Module.concat(base ++ parts)]
  defp nested(_base, _item), do: []

  @doc "A shared app's Mix tasks (`lib/mix/**`): compilers and aliases the root mix.exs names."
  def mix_tasks(root, app),
    do: Path.wildcard(Path.join([root, "apps", Atom.to_string(app), "lib/mix/**/*.ex"])) |> Enum.map(&Path.relative_to(&1, root))
end
