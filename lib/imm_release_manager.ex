defmodule ImmReleaseManager do
  @moduledoc """
  Runs the components declared in `config :imm_release_manager, components: [...]`.

  The library starts the active components itself, so the host app needs no
  Application module. Use `active?/1` in `config/runtime.exs` to read a component's
  settings only when it runs.
  """
  alias ImmReleaseManager.{Components, Selection}

  @doc "Components running in this VM, after ACTIVE_COMPONENTS, RELEASE_NAME and defaults."
  def active, do: Selection.active(Components.all(), System.get_env())

  @doc "True when the component runs in this VM. Safe to call from `config/runtime.exs`."
  def active?(name), do: name in active()
end
