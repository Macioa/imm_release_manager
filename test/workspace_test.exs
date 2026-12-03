defmodule ImmReleaseManager.WorkspaceTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Workspace

  @tag :tmp_dir
  test "compile_closure follows use, import, aliases and grouped aliases to their files", %{tmp_dir: dir} do
    files = %{
      "a/controller.ex" => "defmodule A.Controller do\n  use AWeb, :controller\n  alias A.Accounts.{User}\nend\n",
      "a/a_web.ex" => "defmodule AWeb do\n  defmacro __using__(_), do: quote(do: import(A.Helpers))\nend\n",
      "a/user.ex" => "defmodule A.Accounts.User do\nend\n",
      "a/helpers.ex" => "defmodule A.Helpers do\nend\n",
      "a/unused.ex" => "defmodule A.Unused do\nend\n"
    }

    Enum.each(files, fn {file, body} ->
      File.mkdir_p!(Path.join(dir, Path.dirname(file)))
      File.write!(Path.join(dir, file), body)
    end)

    defined_in = [
      {A.Controller, "a/controller.ex"},
      {AWeb, "a/a_web.ex"},
      {A.Accounts.User, "a/user.ex"},
      {A.Helpers, "a/helpers.ex"},
      {A.Unused, "a/unused.ex"}
    ]

    assert Enum.sort(Workspace.compile_closure(["a/controller.ex"], defined_in, dir)) ==
             ["a/a_web.ex", "a/controller.ex", "a/helpers.ex", "a/user.ex"]
  end
end
