defmodule ImmReleaseManager.Plan do
  @moduledoc """
  Which components a release holds. Written into the release when it is built
  (`releases/<vsn>/imm_release_manager.term`) and read when it boots.
  """
  @file_name "imm_release_manager.term"

  @doc "Release step: removes the apps of an older build of this release, which `--overwrite` keeps."
  def clean(release) do
    Enum.each(["lib", "releases"], &File.rm_rf!(Path.join(release.path, &1)))
    release
  end

  @doc "Release step: records the release's components."
  def write(release) do
    File.write!(Path.join(release.version_path, @file_name), :erlang.term_to_binary(%{built: release.options[:imm_release_manager]}))
    release
  end

  @doc "The release's plan, or nil outside a release (Mix runs every app itself)."
  def read(env \\ System.get_env()) do
    path = Path.join([env["RELEASE_ROOT"] || "", "releases", env["RELEASE_VSN"] || "", @file_name])
    if env["RELEASE_ROOT"] && File.regular?(path), do: path |> File.read!() |> :erlang.binary_to_term()
  end
end
