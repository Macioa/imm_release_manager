defmodule ImmReleaseManager.Children do
  @moduledoc """
  Shakes a shared app's Application children. In a component build, the shared app's
  Application module is recompiled so that `Supervisor.start_link(children, opts)` becomes
  `Supervisor.start_link(ImmReleaseManager.Children.keep(children, kept), opts)`.
  """

  @doc "The children whose module is in `kept`."
  def keep(children, kept), do: Enum.filter(children, &(module(&1) in kept))

  @doc """
  `children` without those whose module is in `dropped`: a function `process_on` channel's
  worker modules, when a shared app lists them as children. imm_queue skips its own consumers.
  """
  def drop(children, []), do: children
  def drop(children, dropped), do: Enum.reject(children, &(module(&1) in dropped))

  @doc "The module a child spec starts: `Mod`, `{Mod, arg}` or `%{start: {Mod, _, _}}`."
  def module({module, _arg}) when is_atom(module), do: module
  def module(%{start: {module, _, _}}), do: module
  def module(module) when is_atom(module), do: module

  @doc """
  The children an Application module starts, found by running a copy of its `start/2`
  that returns them instead of starting them. `:error` when it does not call
  `Supervisor.start_link/2`.
  """
  def of(app_module) do
    with {:ok, forms} <- forms(app_module),
         {forms, true} <- replace_start_link(forms, &throw_children/2),
         copy = :"#{app_module}.ImmChildren",
         {:ok, ^copy, binary} <- forms |> rename(copy) |> :compile.forms([:return_errors]) do
      :code.load_binary(copy, ~c"nofile", binary)
      children(copy)
    else
      _ -> :error
    end
  end

  defp children(copy) do
    copy.start(:normal, [])
    :error
  catch
    {:imm_children, children} -> {:ok, children}
  after
    :code.purge(copy)
    :code.delete(copy)
  end

  @doc "Recompiles the Application module in `ebin` to start only the children whose module is in `kept`."
  def rewrite!(app_module, kept, ebin) do
    {:ok, forms} = forms(app_module)
    {forms, true} = replace_start_link(forms, &keep_children(&1, &2, kept))
    {:ok, ^app_module, binary} = :compile.forms(forms, [:return_errors])
    File.write!(Path.join(ebin, "#{app_module}.beam"), binary)
  end

  defp forms(module) do
    case :beam_lib.chunks(:code.which(module), [:abstract_code]) do
      {:ok, {_, [abstract_code: {:raw_abstract_v1, forms}]}} -> {:ok, forms}
      _ -> :error
    end
  end

  # Every `'Elixir.Supervisor':start_link(Children, Opts)` call in the module
  defp replace_start_link(forms, replace) do
    {forms, found} = walk(forms, replace, false)
    {forms, found}
  end

  defp walk({:call, line, {:remote, _, {:atom, _, Supervisor}, {:atom, _, :start_link}}, [children, opts]}, replace, _found),
    do: {replace.(line, [children, opts]), true}

  defp walk(term, replace, found) when is_tuple(term) do
    {list, found} = term |> Tuple.to_list() |> walk(replace, found)
    {List.to_tuple(list), found}
  end

  defp walk(list, replace, found) when is_list(list), do: Enum.map_reduce(list, found, &walk(&1, replace, &2))
  defp walk(term, _replace, found), do: {term, found}

  defp throw_children(line, [children, _opts]),
    do:
      {:call, line, {:remote, line, {:atom, line, :erlang}, {:atom, line, :throw}},
       [{:tuple, line, [{:atom, line, :imm_children}, children]}]}

  defp keep_children(line, [children, opts], kept) do
    filtered = {:call, line, {:remote, line, {:atom, line, __MODULE__}, {:atom, line, :keep}}, [children, :erl_parse.abstract(kept, line)]}
    {:call, line, {:remote, line, {:atom, line, Supervisor}, {:atom, line, :start_link}}, [filtered, opts]}
  end

  defp rename(forms, name), do: Enum.map(forms, &rename_form(&1, name))
  defp rename_form({:attribute, line, :module, _}, name), do: {:attribute, line, :module, name}
  defp rename_form(form, _name), do: form
end
