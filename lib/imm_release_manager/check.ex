defmodule ImmReleaseManager.Check do
  @moduledoc """
  Finds calls to modules a component build left out. A component's code that calls
  another component's code, or a dependency it did not declare, compiles with a
  warning but would crash at runtime; the build fails instead.
  """

  @doc "`{caller, missing_module}` pairs for the compiled modules in `ebin`."
  def missing_calls(ebin) do
    ebin
    |> Path.join("*.beam")
    |> Path.wildcard()
    |> Enum.flat_map(&missing_from/1)
    |> Enum.uniq()
  end

  defp missing_from(beam) do
    {:ok, {caller, [imports: imports]}} = :beam_lib.chunks(String.to_charlist(beam), [:imports])

    imports
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
    |> Enum.reject(&Code.ensure_loaded?/1)
    |> Enum.map(&{caller, &1})
  end

  def message(missing) do
    lines = Enum.map_join(missing, "\n", fn {caller, module} -> "  #{inspect(caller)} calls #{inspect(module)}" end)

    "These modules call code that is not in this build. Add the dependency to the component's :deps, " <>
      "the other component to its :requires, or move the shared code out of the component's :paths:\n" <> lines
  end
end
