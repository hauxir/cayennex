defmodule Cayennex.OverlayTest do
  use ExUnit.Case, async: true

  alias Cayennex.Overlay

  # An upgrade tarball for 2: it runs fix-2 and dep-1, and still carries fix-1
  # from the release before it.
  defp old_tarball(dir) do
    old = Path.join(dir, "old")

    for app <- ["fix-1", "fix-2", "dep-1"] do
      put(old, ["lib", app, "ebin", "marker"], "old")
    end

    put(old, ["releases", "2", "fix.rel"], """
    {release, {"fix", "2"}, {erts, "16.0"},
     [{fix, "2"}, {dep, "1", load}]}.
    """)

    put(old, ["releases", "2", "relup"], "old relup")
    put(old, ["releases", "RELEASES"], "old index")

    tar = Path.join(dir, "fix-2.tar.gz")
    {_, 0} = System.cmd("tar", ["czf", tar, "lib", "releases"], cd: old)
    tar
  end

  defp put(root, path, content) do
    file = Path.join([root | path])
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, content)
  end

  defp read(root, path), do: File.read!(Path.join([root | path]))

  @tag :tmp_dir
  test "brings in the old release and its applications, and nothing older", %{
    tmp_dir: dir
  } do
    rel = Path.join(dir, "rel")
    put(rel, ["lib", "fix-3", "ebin", "marker"], "new")
    put(rel, ["lib", "dep-1", "ebin", "marker"], "new")
    put(rel, ["releases", "RELEASES"], "new index")

    assert :ok = Overlay.old_release(old_tarball(dir), rel, :fix, "2")

    assert read(rel, ["lib", "fix-2", "ebin", "marker"]) == "old"
    assert read(rel, ["releases", "2", "relup"]) == "old relup"

    # What the release before the old one ran stays behind.
    refute File.exists?(Path.join([rel, "lib", "fix-1"]))

    # What the new release assembled is not replaced by the old copy.
    assert read(rel, ["lib", "dep-1", "ebin", "marker"]) == "new"
    assert read(rel, ["lib", "fix-3", "ebin", "marker"]) == "new"
    assert read(rel, ["releases", "RELEASES"]) == "new index"
  end

  @tag :tmp_dir
  test "a tarball without the old release's .rel is an error", %{tmp_dir: dir} do
    rel = Path.join(dir, "rel")
    File.mkdir_p!(rel)

    assert {:error, {:missing_rel, _file, :enoent}} =
             Overlay.old_release(old_tarball(dir), rel, :fix, "1")

    refute File.exists?(Path.join(rel, "lib"))
  end
end
