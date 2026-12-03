defmodule ImmReleaseManager.UiTest do
  use ExUnit.Case, async: true
  alias ImmReleaseManager.Ui

  defp ui!(root, app, out_dir) do
    dir = Path.join([root, "apps", app])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "package.json"), "{}")
    File.write!(Path.join(dir, "vite.config.ts"), ~s|export default defineConfig({ base: "/x/", build: { outDir: "#{out_dir}" } });|)
  end

  @tag :tmp_dir
  test "UIs are the apps/*_ui folders with a package.json", %{tmp_dir: root} do
    ui!(root, "shop_ui", "../shop_web/priv/static/ui")
    ui!(root, "shop_admin_ui", "../shop_web/priv/static/admin")
    File.mkdir_p!(Path.join(root, "apps/shop_web"))
    File.mkdir_p!(Path.join(root, "apps/shop_old_ui"))

    assert Ui.apps(root) == [:shop_admin_ui, :shop_ui]
    assert Ui.ui?(:shop_ui, root)
    refute Ui.ui?(:shop_web, root)
  end

  @tag :tmp_dir
  test "a UI's static build lands where its vite.config.ts outDir says", %{tmp_dir: root} do
    ui!(root, "shop_admin_ui", "../shop_web/priv/static/admin")
    assert Ui.static_dir(root, :shop_admin_ui) == "apps/shop_web/priv/static/admin"
  end
end
