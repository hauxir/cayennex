defmodule Cayennex.Overlay do
  @moduledoc """
  Lays the old release over an assembled new one, so the build dir holds both
  versions for `Cayennex.Relup`: the old `releases/<old>` and the `lib/`
  directories of the applications the old release ran.

  Only those. An upgrade tarball is the next upgrade's old tarball, so it
  carries the `lib/` directories of the release before it too; copying its
  whole `lib/` would hand every earlier version on to each new tarball, which
  then grows by one application version per deploy for as long as upgrades
  stay hot.
  """

  @doc """
  Copy `releases/<old_vsn>` and the old release's application directories from
  `old_tarball` into `release_dir`.

  An application directory the new release already has (same name, so same
  version) is left as assembled: it is the one the new release will run.
  """
  @spec old_release(String.t(), String.t(), atom, String.t()) :: :ok | {:error, term}
  def old_release(old_tarball, release_dir, name, old_vsn) do
    tmp =
      Path.join(
        System.tmp_dir!(),
        "old-#{old_vsn}-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(tmp)

    try do
      with :ok <- untar(old_tarball, tmp),
           old_rel = Path.join([tmp, "releases", old_vsn]),
           {:ok, apps} <- rel_apps(Path.join(old_rel, "#{name}.rel")) do
        Enum.each(apps, fn dir ->
          copy_new(Path.join([tmp, "lib", dir]), Path.join([release_dir, "lib", dir]))
        end)

        File.cp_r!(old_rel, Path.join([release_dir, "releases", old_vsn]))
        :ok
      end
    after
      File.rm_rf(tmp)
    end
  end

  defp untar(tarball, into) do
    case System.cmd("tar", ["xzf", Path.expand(tarball), "-C", into], stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, code} -> {:error, {:untar_failed, code, out}}
    end
  end

  # The `lib/` directory names ("<app>-<vsn>") of a .rel file's applications.
  defp rel_apps(rel_file) do
    case :file.consult(String.to_charlist(rel_file)) do
      {:ok, [{:release, _rel, _erts, apps}]} ->
        {:ok, Enum.map(apps, &"#{elem(&1, 0)}-#{elem(&1, 1)}")}

      {:ok, other} ->
        {:error, {:bad_rel, rel_file, other}}

      {:error, reason} ->
        {:error, {:missing_rel, rel_file, reason}}
    end
  end

  # A directory the old tarball lacks is left for Relup to report, if it turns
  # out to be one the upgrade needs.
  defp copy_new(from, to) do
    if File.dir?(from) and not File.exists?(to), do: File.cp_r!(from, to)
  end
end
