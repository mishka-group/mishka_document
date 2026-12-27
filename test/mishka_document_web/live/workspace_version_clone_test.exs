# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.WorkspaceVersionCloneTest do
  @moduledoc """
  The versions screen's Clone row action, as an admin uses it: the button on each row for an admin
  who may write versions and pages, the version form it opens with that version chosen, the copy it
  runs and what the screen shows after it.
  """
  use MishkaDocument.ConnCase

  @moduletag :capture_log

  import Phoenix.LiveViewTest
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Runtime.States.SiteState
  alias MishkaDocument.{Section, WorkspaceVersion}

  require Ash.Query

  @workspace "admin:dashboard:document:workspace"
  @section "admin:dashboard:document:section"

  @clone_button ~s(button[phx-value-event="clone"])
  @form "#workspace_version_form-form"
  @source ~s(#{@form} input[name="_search_source_version_id"])
  @window "workspace-version-form-modal"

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
        name: "Clone Handbook",
        status: :active,
        skip_version: true
      )

    source =
      create_workspace_version!(
        workspace_id: workspace.id,
        site_id: site.id,
        version_number: "0.0.9",
        status: :draft
      )

    page = create_section!(site_id: site.id, workspace_version_id: source.id, slug: "intro")
    create_section!(site_id: site.id, workspace_version_id: source.id, slug: "usage")
    create_note!(site_id: site.id, section_id: page.id)

    {:ok, conn: conn, site: site, workspace: workspace, source: source}
  end

  defp log_in(conn, names, site) do
    user = create_user_with_permissions!(names, site_id: site.id)

    conn
    |> Plug.Test.init_test_session(%{})
    |> Plug.Conn.put_session(:master_mode, false)
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
  end

  defp open_versions(conn, workspace) do
    {:ok, view, _html} = live(conn, "/admin/dashboard/document/workspace-version/#{workspace.id}")
    render_async(view, 5_000)
    view
  end

  defp open_clone(view, source) do
    view
    |> element(~s(#{@clone_button}[phx-value-values*="#{source.id}"]))
    |> render_click()

    render_async(view, 5_000)
    view
  end

  defp versions(workspace, site) do
    WorkspaceVersion
    |> Ash.Query.filter(workspace_id == ^workspace.id)
    |> Ash.read!(tenant: site.id, authorize?: false)
  end

  test "an admin of versions and pages is given Clone on each row", %{
    conn: conn,
    site: site,
    workspace: workspace,
    source: source
  } do
    view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

    assert has_element?(view, ~s(#{@clone_button}[phx-value-values*="#{source.id}"]))
  end

  test "an admin of versions alone is not given Clone", %{
    conn: conn,
    site: site,
    workspace: workspace
  } do
    view = conn |> log_in([@workspace], site) |> open_versions(workspace)

    assert has_element?(view, "#workspace-versions-table")
    refute has_element?(view, @clone_button)
  end

  test "Clone opens the new version's form with that version chosen, as a draft", %{
    conn: conn,
    site: site,
    workspace: workspace,
    source: source
  } do
    view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)
    open_clone(view, source)

    assert_push_event(view, "gervaz:exec-js", %{target: @window})
    assert has_element?(view, ~s(#{@source}[value^="0.0.9"]))

    assert has_element?(
             view,
             ~s(#{@form} select[name="form[status]"] option[value=draft][selected])
           )

    assert has_element?(view, ~s(#{@form} input[name="form[version_number]"]))
  end

  test "saving it copies the version, closes the form and says what was copied", %{
    conn: conn,
    site: site,
    workspace: workspace,
    source: source
  } do
    view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)
    open_clone(view, source)

    view
    |> form(@form, form: %{version_number: "0.0.10", version_name: "Next", description: "Copied"})
    |> render_submit()

    html = render_async(view, 10_000)

    assert unmarked(html) =~ "Version 0.0.10 created from 0.0.9"
    assert unmarked(html) =~ "2 pages, 1 note copied"

    assert_push_event(view, "gervaz:exec-js", %{target: @window, js: "[[\"add_class\"" <> _hides})

    assert %WorkspaceVersion{} =
             copy = Enum.find(versions(workspace, site), &(&1.version_number == "0.0.10"))

    assert copy.source_version_id == source.id
    assert copy.version_name == "Next"
    assert copy.status == :draft
    refute copy.is_latest_for_version

    assert Section
           |> Ash.Query.filter(workspace_version_id == ^copy.id)
           |> Ash.count!(tenant: site.id, authorize?: false) == 2

    render_async(view, 5_000)
    assert has_element?(view, ~s(#{@clone_button}[phx-value-values*="#{copy.id}"]))
  end

  test "a version number the document has is shown on the form, and nothing is copied", %{
    conn: conn,
    site: site,
    workspace: workspace,
    source: source
  } do
    view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)
    open_clone(view, source)

    view
    |> form(@form, form: %{version_number: "0.0.9"})
    |> render_submit()

    render_async(view, 10_000)

    assert unmarked(render(element(view, @form))) =~
             "Version number must be unique within a workspace."

    assert has_element?(view, ~s(#{@source}[value^="0.0.9"]))
    assert length(versions(workspace, site)) == 1
  end

  test "Add Version after a Clone starts with no version chosen", %{
    conn: conn,
    site: site,
    workspace: workspace,
    source: source
  } do
    view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)
    open_clone(view, source)

    view |> element("#add-workspace-version-btn") |> render_click()
    render_async(view, 5_000)
    refute has_element?(view, ~s(#{@source}[value^="0.0.9"]))

    view
    |> form(@form, form: %{version_number: "2.0.0", status: "draft"})
    |> render_submit()

    copy = Enum.find(versions(workspace, site), &(&1.version_number == "2.0.0"))
    assert copy.source_version_id == nil
  end

  test "a master clones a version of any site from its row", %{
    conn: conn,
    site: site,
    workspace: workspace,
    source: source
  } do
    master = create_user_with_permissions!(["admin:dashboard:*"])

    view =
      conn
      |> Plug.Test.init_test_session(%{})
      |> Plug.Conn.put_session(:master_mode, false)
      |> AshAuthentication.Plug.Helpers.store_in_session(master)
      |> open_versions(workspace)
      |> open_clone(source)

    view |> form(@form, form: %{version_number: "0.0.11"}) |> render_submit()

    assert view |> render_async(10_000) |> unmarked() =~ "Version 0.0.11 created from 0.0.9"

    assert %{source_version_id: source_id} =
             Enum.find(versions(workspace, site), &(&1.version_number == "0.0.11"))

    assert source_id == source.id
  end

  describe "the version form's Clone from" do
    @version_form "#workspace_version_form-form"
    @search ~s(input[name="_search_source_version_id"])

    defp option(version),
      do:
        ~s(button[phx-click="relation_select"][phx-value-filter="source_version_id"][phx-value-id="#{version.id}"])

    defp search(view, term) do
      view
      |> element(@version_form)
      |> render_change(%{
        "_search_source_version_id" => term,
        "_target" => ["_search_source_version_id"]
      })

      view
    end

    test "lists only this document's versions", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source
    } do
      other_document = create_workspace!(site_id: site.id, skip_version: true)

      elsewhere =
        create_workspace_version!(
          workspace_id: other_document.id,
          site_id: site.id,
          version_number: "0.0.77"
        )

      other_site = create_site!()

      far =
        create_workspace_version!(
          workspace_id: create_workspace!(site_id: other_site.id, skip_version: true).id,
          site_id: other_site.id,
          version_number: "0.0.88"
        )

      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)
      search(view, "0.0")

      assert has_element?(view, option(source))
      refute has_element?(view, option(elsewhere))
      refute has_element?(view, option(far))
    end

    test "creating with a source copies its pages and notes, keeping the status given", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source
    } do
      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      view |> search("0.0.9") |> element(option(source)) |> render_click()

      view
      |> form(@version_form, form: %{version_number: "1.0.0", status: "beta"})
      |> render_submit()

      html = render(view)

      assert unmarked(html) =~ "Version 1.0.0 created from 0.0.9"
      assert unmarked(html) =~ "2 pages, 1 note copied"

      copy = Enum.find(versions(workspace, site), &(&1.version_number == "1.0.0"))
      assert copy.source_version_id == source.id
      assert copy.status == :beta

      assert Section
             |> Ash.Query.filter(workspace_version_id == ^copy.id)
             |> Ash.count!(tenant: site.id, authorize?: false) == 2
    end

    test "creating with no source writes an empty version, as before", %{
      conn: conn,
      site: site,
      workspace: workspace
    } do
      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      view
      |> form(@version_form, form: %{version_number: "2.0.0", status: "draft"})
      |> render_submit()

      html = render(view)

      assert unmarked(html) =~ "Workspace version created successfully"

      copy = Enum.find(versions(workspace, site), &(&1.version_number == "2.0.0"))
      assert copy.source_version_id == nil

      refute Section
             |> Ash.Query.filter(workspace_version_id == ^copy.id)
             |> Ash.exists?(tenant: site.id, authorize?: false)
    end

    test "a master is offered the document's versions on its site", %{
      conn: conn,
      workspace: workspace,
      source: source
    } do
      master = create_user_with_permissions!(["admin:dashboard:*"])

      view =
        conn
        |> Plug.Test.init_test_session(%{})
        |> Plug.Conn.put_session(:master_mode, false)
        |> AshAuthentication.Plug.Helpers.store_in_session(master)
        |> open_versions(workspace)

      search(view, "0.0")
      assert has_element?(view, option(source))
    end

    test "an admin who may not write pages is not offered it", %{
      conn: conn,
      site: site,
      workspace: workspace
    } do
      view = conn |> log_in([@workspace], site) |> open_versions(workspace)

      assert has_element?(view, @version_form)
      refute has_element?(view, "#{@version_form} #{@search}")
    end

    test "editing shows the source read-only, and a forged one is not saved", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source
    } do
      admin = create_user_with_permissions!([@workspace, @section], site_id: site.id)

      {:ok, copy} =
        WorkspaceVersion
        |> Ash.Changeset.for_create(
          :create,
          %{
            workspace_id: workspace.id,
            version_number: "3.0.0",
            status: :draft,
            source_version_id: source.id
          },
          actor: admin,
          tenant: site.id
        )
        |> Ash.create()

      other = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      view
      |> element(~s(button[phx-click*="row_action"][phx-click*="#{copy.id}"][phx-click*="edit"]))
      |> render_click()

      render_async(view, 5_000)

      assert has_element?(view, ~s(#{@version_form} #{@search}[disabled][value^="0.0.9"]))

      view
      |> element(@version_form)
      |> render_submit(%{
        "form" => %{"version_name" => "Renamed", "source_version_id" => other.id},
        "source_version_id" => other.id
      })

      saved = Ash.get!(WorkspaceVersion, copy.id, tenant: site.id, authorize?: false)
      assert saved.version_name == "Renamed"
      assert saved.source_version_id == source.id
    end
  end

  describe "deleting and making independent" do
    defp delete_button(version), do: ~s(button[phx-click="delete"][phx-value-id="#{version.id}"])

    defp detach_button(version),
      do: ~s(button[phx-value-event="detach"][phx-value-id="#{version.id}"])

    defp confirm_of(view, selector) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(selector)
      |> LazyHTML.attribute("data-confirm")
      |> List.first()
      |> unmarked()
    end

    defp clone!(source, actor, number) do
      WorkspaceVersion
      |> Ash.Changeset.for_create(
        :clone,
        %{source_version_id: source.id, version_number: number},
        actor: actor,
        tenant: actor.site_id
      )
      |> Ash.create!()
    end

    setup %{site: site, source: source} do
      admin = create_user_with_permissions!([@workspace, @section], site_id: site.id)
      child = clone!(source, admin, "0.0.10")
      grandchild = clone!(child, admin, "1.0.0")
      {:ok, child: child, grandchild: grandchild}
    end

    test "the delete confirmation warns of every version cloned from it", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source,
      grandchild: grandchild
    } do
      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      assert confirm_of(view, delete_button(source)) =~
               "deleting 0.0.9 also deletes 2 versions cloned from it — 0.0.10, 1.0.0 — with all their pages and notes"

      assert confirm_of(view, delete_button(grandchild)) ==
               "Permanently delete the version “#{grandchild.version_number}”? This cannot be undone."
    end

    test "deleting the source takes its clones off the list", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source,
      child: child,
      grandchild: grandchild
    } do
      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      view |> element(delete_button(source)) |> render_click()
      render_async(view, 5_000)

      assert versions(workspace, site) == []

      for version <- [source, child, grandchild] do
        refute has_element?(view, delete_button(version))
      end
    end

    test "a clone made on the screen is named at once by its source's and ancestors' delete", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source,
      grandchild: grandchild
    } do
      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      view
      |> element(~s(#{@clone_button}[phx-value-values*="#{grandchild.id}"]))
      |> render_click()

      render_async(view, 5_000)
      view |> form(@form, form: %{version_number: "2.0.0"}) |> render_submit()
      render_async(view, 10_000)

      # The new version is heard on each topic the page follows, and each asks the table to read
      # its rows again. The table reads once at a time: the first ask runs, the later ones wait
      # behind it as one read that starts when it answers, and only that read is drawn.
      render_async(view, 5_000)
      render_async(view, 5_000)

      assert confirm_of(view, delete_button(grandchild)) =~
               "deleting 1.0.0 also deletes 1 version cloned from it — 2.0.0"

      assert confirm_of(view, delete_button(source)) =~ "0.0.10, 1.0.0, 2.0.0"
    end

    test "Make independent is offered on a clone only, and unties it", %{
      conn: conn,
      site: site,
      workspace: workspace,
      source: source,
      child: child
    } do
      view = conn |> log_in([@workspace, @section], site) |> open_versions(workspace)

      refute has_element?(view, detach_button(source))
      assert has_element?(view, detach_button(child))

      assert confirm_of(view, detach_button(child)) ==
               "0.0.10 will no longer be tied to 0.0.9; deleting 0.0.9 will not delete it."

      view |> element(detach_button(child)) |> render_click()
      render_async(view, 5_000)

      assert %{source_version_id: nil} =
               Ash.get!(WorkspaceVersion, child.id, tenant: site.id, authorize?: false)

      refute has_element?(view, detach_button(child))
    end

    test "an admin who may not write pages is not offered Make independent", %{
      conn: conn,
      site: site,
      workspace: workspace,
      child: child
    } do
      view = conn |> log_in([@workspace], site) |> open_versions(workspace)

      assert has_element?(view, delete_button(child))
      refute has_element?(view, detach_button(child))
    end
  end
end
