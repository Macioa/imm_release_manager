defmodule ImmReleaseManager.Index do
  @moduledoc """
  What the compiled code says, read from the .beam files in the build:

    * `refs` - every atom in a module's code, literals included (aliases, `plug MyRouter`,
      `{Controller, :action}` route data). A module no kept code names is never reached.
    * `calls` - modules the code calls (a subset of `refs`)
    * `impl_for` - the struct a protocol implementation is for
  """

  @doc "`%{module => info}` for every module of the apps."
  def modules(apps), do: apps |> Enum.flat_map(&app_modules/1) |> Map.new(&{&1, info(&1)})

  @doc "`%{app => %{modules, required, mod, shared, umbrella}}`, read from each app's .app file."
  def apps(apps, shared, umbrella \\ []) do
    Map.new(apps, fn app ->
      optional = Application.spec(app, :optional_applications) || []

      mod =
        case Application.spec(app, :mod) do
          {module, _} -> module
          _ -> nil
        end

      {app,
       %{
         modules: app_modules(app),
         required: (Application.spec(app, :applications) || []) -- optional,
         mod: mod,
         shared: app in shared,
         umbrella: app in umbrella
       }}
    end)
  end

  def app_modules(app) do
    Application.load(app)
    Application.spec(app, :modules) || []
  end

  def info(module) do
    path = :code.which(module)
    {:ok, {_, [exports: exports, imports: imports]}} = :beam_lib.chunks(path, [:exports, :imports])

    %{
      refs: refs(path),
      calls: imports |> Enum.map(&elem(&1, 0)) |> Enum.uniq(),
      impl_for: if({:__impl__, 1} in exports, do: module.__impl__(:for))
    }
  end

  # Debug info holds literals too. Without it (some Erlang packages), the atom table still holds every call.
  defp refs(path) do
    case :beam_lib.chunks(path, [:abstract_code]) do
      {:ok, {_, [abstract_code: {:raw_abstract_v1, forms}]}} -> forms |> atoms() |> Enum.uniq()
      _ -> atom_table(path)
    end
  end

  defp atom_table(path) do
    {:ok, {_, [atoms: atoms]}} = :beam_lib.chunks(path, [:atoms])
    Enum.map(atoms, &elem(&1, 1))
  end

  defp atoms({:atom, _, atom}), do: [atom]
  defp atoms(term) when is_tuple(term), do: term |> Tuple.to_list() |> atoms()
  defp atoms(list) when is_list(list), do: Enum.flat_map(list, &atoms/1)
  defp atoms(_), do: []
end
