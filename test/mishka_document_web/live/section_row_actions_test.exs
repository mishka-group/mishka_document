# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.SectionRowActionsTest do
  @moduledoc """
  A section's own row archives it, restores it and deletes it for good, for a site admin as for a
  master, each after a question that names the section, as a collection's and a tag's row do.
  """
  use MishkaDocument.ConnCase

  @moduletag :capture_log

  import Phoenix.LiveViewTest
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Runtime.States.SiteState
  alias MishkaDocument.Section

  @await 5_000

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

    workspace = create_workspace!(site_id: site.id, skip_version: true)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    section =
      create_section!(
        site_id: site.id,
        workspace_version_id: version.id,
        title: "Getting started"
      )

    {:ok, conn: conn, site: site, version: version, section: section}
  end

  defp open(ctx, host, user) do
    await_event_announcements()

    {:ok, view, _html} =
      ctx.conn
      |> Map.put(:host, host)
      |> Map.update!(:req_headers, &[{"host", host} | List.keydelete(&1, "host", 0)])
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)
      |> live("/admin/dashboard/document/sections/#{ctx.version.id}")

    render_async(view, @await)
    render_async(view, @await)
    view
  end

  defp close(view) do
    render_async(view, @await)
    GenServer.stop(view.pid)
  end

  defp press(view, label, section) do
    button = element(view, ~s|button[phx-value-id="#{section.id}"]|, label)

    question =
      button |> render() |> LazyHTML.from_fragment() |> LazyHTML.attribute("data-confirm")

    render_click(button)
    render_async(view, @await)
    question |> List.first() |> String.replace(~r/[\x{2066}-\x{2069}]/u, "")
  end

  defp show_archived(view), do: show(view, "archived")
  defp show_active(view), do: show(view, "active")

  defp show(view, status) do
    view
    |> element(~s|button[phx-click="archive_filter"][phx-value-status="#{status}"]|)
    |> render_click()

    render_async(view, @await)
  end

  # Where the site finds the section: in its list, in its archive or nowhere.
  defp kept(section, site) do
    for {place, action} <- [listed: :read, archived: :archived],
        found <- read(action, site).results,
        found.id == section.id,
        do: place
  end

  defp read(action, site),
    do: Ash.read!(Section, action: action, tenant: site.id, authorize?: false, page: [limit: 20])

  test "archives, restores and deletes the section for a site admin", ctx do
    view = open(ctx, ctx.site.host, create_user_with_permissions!(["*"], site_id: ctx.site.id))

    assert press(view, "Archive", ctx.section) == "Archive the section “Getting started”?"
    assert kept(ctx.section, ctx.site) == [:archived]

    show_archived(view)
    assert press(view, "Restore", ctx.section) == "Restore the section “Getting started”?"
    assert kept(ctx.section, ctx.site) == [:listed]

    Ash.destroy!(ctx.section, authorize?: false, tenant: ctx.site.id)
    show_active(view)
    show_archived(view)

    assert press(view, "Delete permanently", ctx.section) ==
             "Permanently delete the section “Getting started”? This cannot be undone."

    assert kept(ctx.section, ctx.site) == []
    close(view)
  end

  test "archives the section for a master", ctx do
    view = open(ctx, "localhost", create_user_with_permissions!(["*"], site_id: nil))

    assert press(view, "Archive", ctx.section) == "Archive the section “Getting started”?"
    assert kept(ctx.section, ctx.site) == [:archived]
    close(view)
  end
end
