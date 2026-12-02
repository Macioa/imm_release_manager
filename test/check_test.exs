defmodule ImmReleaseManager.CheckTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Check

  @tag :tmp_dir
  test "reports calls to modules that are not in the build", %{tmp_dir: dir} do
    source = """
    defmodule CheckFixture do
      def ok, do: Enum.count([])
      def missing, do: Phoenix.NotInThisBuild.call()
    end
    """

    [{module, beam}] = Code.compile_string(source)
    File.write!(Path.join(dir, "#{module}.beam"), beam)

    assert Check.missing_calls(dir) == [{CheckFixture, Phoenix.NotInThisBuild}]
    assert Check.message(Check.missing_calls(dir)) =~ "CheckFixture calls Phoenix.NotInThisBuild"
  end
end
