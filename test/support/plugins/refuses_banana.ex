# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.Plugins.RefusesBanana do
  @moduledoc """
  Test plugins of the two events that ask before a page or a note is made: each tells the
  `:__plugin_hook_probe__` process that it was asked and for which site, and refuses a title with "banana" in it.
  """

  @doc "The answer of both: the changeset, with an error on the title when it says banana."
  def answer(changeset, what, meta) do
    title = Ash.Changeset.get_attribute(changeset, :title)

    if pid = Process.whereis(:__plugin_hook_probe__),
      do: send(pid, {:asked, what, title, meta.site_id})

    case title =~ "banana" do
      true ->
        {:reply, :halt,
         Ash.Changeset.add_error(changeset, field: :title, message: "No banana here.")}

      false ->
        {:reply, changeset}
    end
  end

  defmodule Section do
    @moduledoc "Answers `document:section:before_create`."
    use MishkaInstaller.Event.Hook, event: "document:section:before_create"

    @impl true
    def call(changeset, meta),
      do: MishkaDocument.Test.Plugins.RefusesBanana.answer(changeset, :section, meta)
  end

  defmodule Note do
    @moduledoc "Answers `document:note:before_create`."
    use MishkaInstaller.Event.Hook, event: "document:note:before_create"

    @impl true
    def call(changeset, meta),
      do: MishkaDocument.Test.Plugins.RefusesBanana.answer(changeset, :note, meta)
  end
end
