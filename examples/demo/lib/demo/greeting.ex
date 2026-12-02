defmodule Demo.Greeting do
  @moduledoc "Shared code: in no component's :paths, so every build keeps it."
  def shout(text), do: String.upcase(text) <> "!"
end
