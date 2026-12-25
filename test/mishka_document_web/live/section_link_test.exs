# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.SectionLinkTest do
  @moduledoc """
  The address of one page and one note (`?section=<id>`, `?note=<id>` on the Sections page), which
  an agent receipt's "Open the record" leads to (`MishkaDocument.Plugins.ReceiptLinks`): it opens the
  record in its form for a site admin and a master, and says so when it is gone, archived, another
  site's or no id.
  """
  use MishkaDocument.ConnCase

  @moduletag :capture_log

  import Phoenix.LiveViewTest
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Runtime.States.SiteState
  alias MishkaDocument.Plugins.ReceiptLinks

  @sections "/admin/dashboard/document/sections/"
  @await 5_000
  @form "#section_form-form"

  setup %{conn: conn} do
    SiteState.clear()
    :ok = Swoosh.TestAssertions.set_swoosh_global()
    :persistent_term.put(:mishka_installed, true)

    on_exit(fn ->
      :persistent_term.erase(:mishka_installed)
      SiteState.clear()
    end)

    home = create_site!(name: "localhost", host: "localhost", active: true, master: true)
    site = create_site!(host: "one.localhost", active: true)

    for one <- [home, site] do
      one
      |> Map.take([:id, :name, :host, :priority, :active, :master])
      |> SiteState.save()

      :ok = MishkaCmsCore.Install.Extensions.mark_installed!(one.id, :mishka_document, "test")
    end

    {version, section} = page!(site, "The one page")
    note = create_note!(site_id: site.id, section_id: section.id, title: "The one note")

    {:ok, conn: conn, site: site, version: version, section: section, note: note}
  end

  defp page!(site, title) do
    workspace = create_workspace!(site_id: site.id, skip_version: true)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    {version, create_section!(site_id: site.id, workspace_version_id: version.id, title: title)}
  end

  defp open(conn, host, user, address) do
    await_event_announcements()

    {:ok, view, _html} =
      conn
      |> Map.put(:host, host)
      |> Map.update!(:req_headers, &[{"host", host} | List.keydelete(&1, "host", 0)])
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)
      |> live(address)

    render_async(view, @await)
    render_async(view, @await)
    view
  end

  defp link(resource, id, site_id) do
    asked = %{
      resource: "MishkaDocument." <> resource,
      subject_id: id,
      link: nil,
      site_id: site_id
    }

    {:reply, %{link: link}} = ReceiptLinks.call(asked)
    link
  end

  defp admin(site), do: create_user_with_permissions!(["*"], site_id: site.id)

  defp readers(ctx) do
    [
      {ctx.site.host, admin(ctx.site)},
      {"localhost", create_user_with_permissions!(["*"], site_id: nil)}
    ]
  end

  test "a receipt of a page leads to it, open in its form", ctx do
    %{path: path} = link("Section", ctx.section.id, ctx.site.id)
    assert path == @sections <> ctx.version.id <> "?section=" <> ctx.section.id

    for {host, user} <- readers(ctx) do
      view = open(ctx.conn, host, user, path)

      assert has_element?(view, "#{@form}[method=put]")
      assert has_element?(view, "#{@form} [value='The one page']")
      assert_push_event(view, "gervaz:exec-js", %{target: "section-form-modal"})
    end
  end

  test "a receipt of a note leads to it, open in its form on the page's version", ctx do
    %{path: path} = link("Note", ctx.note.id, ctx.site.id)
    assert path == @sections <> ctx.version.id <> "?note=" <> ctx.note.id

    for {host, user} <- readers(ctx) do
      view = open(ctx.conn, host, user, path)
      assert has_element?(view, "#note-form-modal form[method=put] [value='The one note']")
    end
  end

  test "a record that is gone, another site's or of another kind has no link", ctx do
    other = create_site!(host: "two.localhost", active: true)
    Ash.destroy!(ctx.section, authorize?: false, tenant: ctx.site.id)

    assert link("Section", ctx.section.id, ctx.site.id) == nil
    assert link("Section", Ecto.UUID.generate(), ctx.site.id) == nil
    assert link("Section", "not-an-id", ctx.site.id) == nil
    assert link("Note", ctx.note.id, other.id) == nil
    assert link("Workspace", ctx.version.workspace_id, ctx.site.id) == nil
  end

  test "an address of a record that is not there to read opens no form and says so", ctx do
    {_version, theirs} = page!(create_site!(host: "two.localhost", active: true), "Theirs")

    for {query, words} <- [
          {"section=" <> theirs.id, "Section not found or access denied"},
          {"section=not-an-id", "Section not found or access denied"},
          {"note=" <> Ecto.UUID.generate(), "Note not found"}
        ] do
      address = @sections <> ctx.version.id <> "?" <> query
      view = open(ctx.conn, ctx.site.host, admin(ctx.site), address)

      assert has_element?(view, "#flash-error", words)
      refute has_element?(view, "#{@form}[method=put]")
      refute has_element?(view, "#note-form-modal")
    end
  end
end
