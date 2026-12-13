# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.AdminDatesTest do
  @moduledoc """
  The dates the document admin writes are in the reader's language (`MishkaCmsCore.Localized`):
  its digits, its order and its month names, never a fixed `2026-07-03 18:04`.

  A draft's row detail is the HTML the page hands its table (`send_update/2` with
  `:expanded_html`) once the row's read answers, so the test hands the page that answer and reads
  what it sends.
  """
  use MishkaDocument.DataCase, async: false

  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Localized
  alias MishkaCmsCore.Runtime.Languages
  alias MishkaDocumentWeb.Live.Admin.Dashboard.{NoteDraft, SectionDraft}

  @applied ~U[2026-07-03 18:04:00Z]

  setup do
    site = create_site!()

    version =
      create_workspace_version!(
        workspace_id: create_workspace!(site_id: site.id, skip_version: true).id,
        site_id: site.id,
        status: :draft
      )

    {:ok, site: site, version: version}
  end

  test "a note draft's row writes when it was applied in the reader's language", ctx do
    draft =
      [site_id: ctx.site.id, workspace_version_id: ctx.version.id]
      |> create_note_draft!()
      |> applied(ctx.site)

    assert_written_by_reader(NoteDraft.Index, %{note_draft: draft})
  end

  test "a page draft's row writes when it was applied in the reader's language", ctx do
    draft =
      [site_id: ctx.site.id, workspace_version_id: ctx.version.id]
      |> create_section_draft!()
      |> applied(ctx.site)

    assert_written_by_reader(SectionDraft.Index, %{section_draft: draft})
  end

  defp applied(draft, site) do
    draft
    |> Ash.Changeset.for_update(:mark_applied, %{applied_at: @applied},
      tenant: site.id,
      authorize?: false
    )
    |> Ash.update!()
  end

  defp assert_written_by_reader(page, data) do
    english = Languages.speaking("en", fn -> row(page, data) end)
    arabic = Languages.speaking("ar", fn -> row(page, data) end)

    refute english =~ "2026-07-03"
    refute arabic =~ "2026-07-03"
    assert english =~ Languages.speaking("en", fn -> Localized.datetime(@applied) end)
    assert arabic =~ Languages.speaking("ar", fn -> Localized.datetime(@applied) end)
  end

  defp row(page, data) do
    {:noreply, _socket} =
      page.handle_async({:load_expanded, "id"}, {:ok, data}, %Phoenix.LiveView.Socket{})

    assert_receive {:phoenix, :send_update, {{_table, _id}, %{expanded_html: html}}}
    html |> rendered_to_string() |> unmarked()
  end
end
