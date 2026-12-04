# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.SectionVersionPickerTest do
  @moduledoc """
  The Sections page's version picker (`MishkaCmsCoreWeb.Live.Admin.Components.SearchPicker`): a
  workspace with more versions than a page of it shows the newest ten, Show more the rest, a search
  narrows them by number or name, and the version picked is the one the page shows.
  """
  use MishkaDocument.ConnCase

  @moduletag :capture_log

  import Phoenix.LiveViewTest
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Runtime.States.SiteState

  @section "admin:dashboard:document:section"
  @site_loads "admin:api:*"
  @await 5_000

  setup %{conn: conn} do
    SiteState.clear()
    :ok = Swoosh.TestAssertions.set_swoosh_global()

    site = create_site!(name: "localhost", host: "localhost", active: true, master: true)

    SiteState.save(%{
      id: site.id,
      name: site.name,
      host: site.host,
      priority: site.priority,
      active: site.active,
      master: site.master
    })

    :persistent_term.put(:mishka_installed, true)

    on_exit(fn ->
      :persistent_term.erase(:mishka_installed)
      SiteState.clear()
    end)

    :ok = MishkaCmsCore.Install.Extensions.mark_installed!(site.id, :mishka_document, "test")

    conn =
      conn
      |> Map.put(:host, "localhost")
      |> Map.update!(:req_headers, &[{"host", "localhost"} | List.keydelete(&1, "host", 0)])

    workspace =
      create_workspace!(
        site_id: site.id,
        name: "Picker Handbook",
        status: :active,
        skip_version: true
      )

    versions =
      for n <- 10..21 do
        create_workspace_version!(
          workspace_id: workspace.id,
          site_id: site.id,
          status: :beta,
          version_number: "#{n}.0.0",
          version_name: "Release #{n}"
        )
      end

    {:ok, conn: conn, site: site, versions: versions}
  end

  defp open_sections(conn, site, version) do
    await_event_announcements()

    user = create_user_with_permissions!([@site_loads, @section], site_id: site.id)

    conn =
      conn
      |> Plug.Test.init_test_session(%{})
      |> Plug.Conn.put_session(:master_mode, false)
      |> AshAuthentication.Plug.Helpers.store_in_session(user)

    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{version.id}")

    render_async(view, @await)
    render_async(view, @await)
    view
  end

  defp drawn(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#section-version-rows > [role=option]")
    |> LazyHTML.attribute("id")
  end

  test "pages and searches the workspace's versions, and shows the one picked", %{
    conn: conn,
    site: site,
    versions: versions
  } do
    [first | _] = versions
    view = open_sections(conn, site, first)

    assert has_element?(view, "#section-version[data-value='#{first.id}']")
    assert has_element?(view, "#section-version-label", "v10.0.0 - Release 10")

    view |> element("#section-version-button") |> render_click()
    render_async(view, @await)
    assert length(drawn(view)) == 10

    view |> element("#section-version-more") |> render_click()
    render_async(view, @await)
    assert length(drawn(view)) == 12
    refute has_element?(view, "#section-version-more")

    view |> with_target("#section-version") |> render_change("search", %{"query" => "release 17"})
    render_async(view, @await)
    picked = Enum.find(versions, &(&1.version_number == "17.0.0"))
    assert drawn(view) == ["section-version-option-#{picked.id}"]

    view |> element("#section-version-option-#{picked.id}") |> render_click()
    assert_patch(view, "/admin/dashboard/document/sections/#{picked.id}")
    render_async(view, @await)

    assert has_element?(view, "#section-version[data-value='#{picked.id}']")
    assert has_element?(view, "#section-version-label", "v17.0.0 - Release 17")
  end

  test "a search that holds no version says so", %{conn: conn, site: site, versions: versions} do
    view = open_sections(conn, site, hd(versions))

    view |> element("#section-version-button") |> render_click()
    render_async(view, @await)

    view
    |> with_target("#section-version")
    |> render_change("search", %{"query" => "no such release"})

    render_async(view, @await)

    assert drawn(view) == []
    assert has_element?(view, "#section-version-empty")
  end
end
