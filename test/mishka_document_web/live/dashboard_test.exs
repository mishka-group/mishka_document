# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.DashboardTest do
  @moduledoc """
  Mounts this extension's admin dashboard as a logged-in master admin — the page-level guard a
  compile cannot give: it renders the real LiveView (dead + connected), so a broken assign in the
  ported React layout surfaces here, and the preserved panels (event logs / issues toggles) are
  asserted still wired.

  The workspaces table and the activity feed both load asynchronously, so those assertions run
  against `render_async/1`.
  """
  use MishkaDocument.ConnCase

  import Phoenix.LiveViewTest
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Accounts.{Permission, User, UserPermission}
  alias MishkaCmsCore.Localized
  alias MishkaCmsCore.Runtime.States.SiteState
  alias MishkaDocument.{Issue, Section}

  require Ash.Query

  @password "Password123!"

  setup %{conn: conn} do
    SiteState.clear()
    :ok = Swoosh.TestAssertions.set_swoosh_global()

    site = master_site()

    SiteState.save(%{
      id: site.id,
      name: site.name,
      host: site.host,
      priority: site.priority,
      active: site.active,
      master: site.master
    })

    :persistent_term.put(:mishka_installed, true)
    on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

    # THIS SITE HAS THE DOCUMENTATION. Everything below is about the dashboard, and a site that has
    # never been set up opens on the installer instead — which is the right answer there and the
    # wrong fixture here. `MishkaDocument.ProvisionTest` is where the installer screen is driven.
    :ok = MishkaCmsCore.Install.Extensions.mark_installed!(site.id, :mishka_document, "test")

    conn =
      conn
      |> Map.put(:host, "localhost")
      |> Map.update!(:req_headers, &[{"host", "localhost"} | List.keydelete(&1, "host", 0)])

    {:ok, conn: conn}
  end

  test "every documentation page says it is powered by Mishka Document, linking to its own page",
       %{
         conn: conn
       } do
    conn = log_in(conn, create_admin("doccredit@example.com"))

    {:ok, view, _html} = live(conn, "/admin/dashboard/document")

    assert has_element?(
             view,
             "#admin-footer a[href='https://mishka.tools/cms/extensions/documentation']",
             "Mishka Document"
           )

    footer = render(element(view, "#admin-footer"))
    assert footer =~ "© #{MishkaCmsCore.Layouts.copyright_years()}"
    assert footer =~ "Powered by"
  end

  test "document dashboard renders the React overview with its real panels still wired", %{
    conn: conn
  } do
    conn = log_in(conn, create_admin("docboss@example.com"))

    {:ok, view, html} = live(conn, "/admin/dashboard/document")

    assert html =~ "Documentation Management"
    # Preserved real functionality: the issues panel is still wired.
    assert has_element?(view, "#toggle-issues-btn")

    # The workspaces table loads asynchronously, so it is only there after the async render.
    assert render_async(view, 5_000) =~ "Workspaces"
    assert has_element?(view, "#workspaces-table_workspaces")

    # Logs are the shared ActivityFeed (same component as the blog / runtime pages), fetched only
    # once the panel is opened. Its skeleton is rendered up front on purpose — the panel opens
    # client-side a round trip before the fetch is asked for — and is replaced by the first result.
    assert has_element?(view, "#document-activity-toggle")
    assert has_element?(view, "#document-activity-skeleton")

    view |> element("#document-activity-toggle") |> render_click()

    assert render_async(view, 5_000) =~ "System Logs"
    refute has_element?(view, "#document-activity-skeleton")
  end

  # THE CSP HAS NO `style-src-attr`, so a `style` attribute on a card draws nothing: the grid is
  # isolated by a class and the completion bar is drawn in SVG, wide as the workspace is done.
  test "the workspace cards carry no style attribute, and draw their completion in SVG", %{
    conn: conn
  } do
    create_workspace!(site_id: master_site().id, name: "Styled Handbook")

    conn = log_in(conn, create_admin("docstyle@example.com"))
    {:ok, view, _html} = live(conn, "/admin/dashboard/document")
    render_async(view, 5_000)

    page = view |> render() |> LazyHTML.from_fragment()
    grid = LazyHTML.query(page, ~s([data-role="wsgrid"]))

    assert Enum.count(grid) == 1
    assert Enum.count(LazyHTML.query(page, ~s(div.isolate [data-role="wsgrid"]))) == 1
    refute Enum.empty?(LazyHTML.query(grid, ~s([data-role="completion-bar"] rect[width])))
    assert Enum.empty?(LazyHTML.query(grid, "[style]"))
  end

  # Restore and Permanent Delete run `:master_unarchive` and `:master_permanent_destroy`, an update
  # and a destroy, on the issue they read first — neither is a generic action to run as one.
  test "a master restores one archived issue and permanently deletes another from the issues panel",
       %{conn: conn} do
    [restored, deleted] = for _ <- 1..2, do: archived_issue!(master_site())

    conn = log_in(conn, create_admin("docboss@example.com"))
    {:ok, view, _html} = live(conn, "/admin/dashboard/document")

    view |> element("#toggle-issues-btn") |> render_click()
    view |> element(~s(#issues-panel button[phx-value-status="archived"])) |> render_click()
    render_async(view, 5_000)

    view
    |> element(~s(#issues-#{restored.id} button[phx-click="unarchive_issue"]))
    |> render_click()

    refute has_element?(view, "#issues-#{restored.id}")

    assert %{archived_at: nil} =
             Ash.get!(Issue, restored.id, action: :master_get, authorize?: false)

    view
    |> element(~s(#issues-#{deleted.id} button[phx-click="permanent_delete_issue"]))
    |> render_click()

    refute has_element?(view, "#issues-#{deleted.id}")
    assert {:error, _gone} = Ash.get(Issue, deleted.id, action: :master_get, authorize?: false)
  end

  # THE FILTER'S VALUE COMES FROM THE BROWSER: only the two the buttons send are taken, and any
  # other string leaves the panel as it was instead of becoming an atom or raising.
  test "the issues panel's archive filter takes only active or archived from the browser", %{
    conn: conn
  } do
    archived = archived_issue!(master_site())

    conn = log_in(conn, create_admin("docfilter@example.com"))
    {:ok, view, _html} = live(conn, "/admin/dashboard/document")

    view |> element("#toggle-issues-btn") |> render_click()
    view |> element(~s(#issues-panel button[phx-value-status="archived"])) |> render_click()
    render_async(view, 5_000)
    assert has_element?(view, "#issues-#{archived.id}")

    for value <- ["nil", "false", "no_such_atom_zq9x", "", nil, %{"a" => "1"}, 7] do
      render_hook(view, "toggle_issues_archive_filter", %{"status" => value})
      render_async(view, 5_000)

      assert Process.alive?(view.pid)
      assert has_element?(view, "#issues-#{archived.id}")
    end

    render_hook(view, "toggle_issues_archive_filter", %{})
    assert Process.alive?(view.pid)

    view |> element(~s(#issues-panel button[phx-value-status="active"])) |> render_click()
    render_async(view, 5_000)
    refute has_element?(view, "#issues-#{archived.id}")
  end

  # A workspace's activity names who did each thing by their account's address. The page is an admin
  # page and loads that account as the admin looking at it, so the address is there to show — and the
  # event a later edit broadcasts is loaded the same way when the page prepends it.
  test "a master opens a workspace's sections page and its activity names the account that acted",
       %{conn: conn} do
    site = master_site()
    writer = create_user!(site_id: site.id, email: "writer@example.com")

    workspace =
      MishkaDocument.Workspace
      |> Ash.Changeset.for_create(
        :create,
        %{name: "Activity Workspace", slug: "activity-ws", status: :active, language: "en"},
        tenant: site.id,
        actor: writer,
        authorize?: false
      )
      |> Ash.create!()

    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    conn = log_in(conn, create_admin("docboss@example.com"))
    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{version.id}")

    # The workspace loads first, and its handler is what starts the activity load: two awaits.
    render_async(view, 5_000)
    assert render_async(view, 5_000) =~ "writer@example.com"

    editor = create_user!(site_id: site.id, email: "editor@example.com")

    workspace
    |> Ash.Changeset.for_update(:update, %{name: "Activity Workspace, renamed"},
      tenant: site.id,
      actor: editor,
      authorize?: false
    )
    |> Ash.update!()

    assert render(view) =~ "editor@example.com"
  end

  test "an expanded section's activity names the account that acted on it", %{conn: conn} do
    site = master_site()
    workspace = create_workspace!(site_id: site.id)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)
    section = create_section!(site_id: site.id, workspace_version_id: version.id)
    sectioner = create_user!(site_id: site.id, email: "sectioner@example.com")

    section
    |> Ash.Changeset.for_update(:update, %{title: "Retitled section"},
      tenant: site.id,
      actor: sectioner,
      authorize?: false
    )
    |> Ash.update!()

    conn = log_in(conn, create_admin("docboss@example.com"))
    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{version.id}")
    render_async(view, 5_000)
    render_async(view, 5_000)

    view
    |> element(~s([phx-click="expand_row"][phx-value-id="#{section.id}"]))
    |> render_click()

    assert render_async(view, 5_000) =~ "sectioner@example.com"
  end

  # THE ADDRESS A DOCUMENT IS READ AT DRAWS ITS VERSION'S FRONT PAGE, so the Sections screen names
  # the one the version being looked at draws there, beside the address.
  test "the Sections screen names the page its version draws at the document's address", %{
    conn: conn
  } do
    site = master_site()
    workspace = create_workspace!(site_id: site.id)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)
    bare = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    create_section!(
      site_id: site.id,
      workspace_version_id: version.id,
      title: "Get started",
      front_page: true
    )

    conn = log_in(conn, create_admin("docfront@example.com"))

    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{version.id}")
    render_async(view, 5_000)
    render_async(view, 5_000)
    assert has_element?(view, "#section-front-page", "Get started")

    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{bare.id}")
    render_async(view, 5_000)
    render_async(view, 5_000)
    refute has_element?(view, "#section-front-page")
  end

  # A GROUP IS ONLY A HEADING, so its card carries no address: a Group chip in place of its slug.
  test "the Sections screen draws a group as a heading with no address", %{conn: conn} do
    site = master_site()
    workspace = create_workspace!(site_id: site.id)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    create_section!(
      site_id: site.id,
      workspace_version_id: version.id,
      title: "Navigation",
      slug: "navigation-group",
      group_heading: true
    )

    conn = log_in(conn, create_admin("docgroup@example.com"))

    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{version.id}")
    render_async(view, 5_000)
    html = render_async(view, 5_000)

    assert has_element?(view, ~s([data-role="sec-group"]), "Group")
    refute html =~ "/navigation-group"
  end

  # A PAGE'S CONTENT IS HTML. Its card and its row in the plain table show the text it reads as, and
  # its words are counted in that text.
  test "the Sections screen previews a page's text, not its markup", %{
    conn: conn
  } do
    site = master_site()
    workspace = create_workspace!(site_id: site.id)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)
    content = ~s(<p dir="auto">Hello <strong>rich</strong> world</p><p>Second &amp; last</p>)
    text = "Hello rich world Second & last"

    section =
      create_section!(
        site_id: site.id,
        workspace_version_id: version.id,
        title: "Rich page",
        content: content
      )

    conn = log_in(conn, create_admin("docpreview@example.com"))

    {:ok, view, _html} = live(conn, "/admin/dashboard/document/sections/#{version.id}")
    render_async(view, 5_000)
    html = render_async(view, 5_000)

    assert has_element?(view, ~s([data-role="seccard"] [data-role="sec-preview"]), text)
    assert has_text?(view, ~s([data-role="seccard"] [data-role="sec-words"]), "6 words")
    refute html =~ "&lt;p"

    row =
      MishkaGervaz.Resource.Info.Table.column(Section, :section_content).render.(section)
      |> rendered_to_string()

    assert row |> LazyHTML.from_fragment() |> LazyHTML.text() |> String.trim() == text
    refute row =~ "&lt;p"
  end

  # THE FIGURES ACROSS THE TOP ARE THE SITE'S OWN, read as the admin looking at them: how many
  # documents, who wrote them, how much of their text both reviews approve and when it last changed.
  # Page views have no source, so there is no card for them.
  test "the dashboard's figures are read from the documents, as the admin looking at them", %{
    conn: conn
  } do
    started = DateTime.utc_now()
    site = master_site()

    [first, second] =
      for email <- ~w(w1@example.com w2@example.com),
          do: create_user!(site_id: site.id, email: email)

    workspace = create_workspace!(site_id: site.id)
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    for {writer, review} <- [{first, :approved}, {second, :pending}] do
      Section
      |> Ash.Changeset.for_create(
        :create,
        %{
          workspace_version_id: version.id,
          title: "By #{writer.email}",
          slug: "by-#{writer.id}",
          language: "en",
          content_review_status: review,
          technical_review_status: review
        },
        tenant: site.id,
        actor: writer,
        authorize?: false
      )
      |> Ash.create!()
    end

    {:ok, view, html} =
      live(log_in(conn, create_admin("docstats@example.com")), "/admin/dashboard/document")

    # The first paint, not the view: the figures are read in the background and take the
    # placeholders' place as soon as they arrive.
    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("#document-stats [data-role=kpi-loading]")
           |> Enum.any?()

    refute html =~ "15.3K"

    render_async(view, 5_000)

    assert figure(view, "documents") == {"1", "+1 this week"}
    assert figure(view, "contributors") == {"2", "2 active in the last day"}
    assert figure(view, "completion") == {"50%", "1 of 2 pages approved"}
    assert {_ago, date} = figure(view, "last-updated")
    # Written since `started`: that day, or the next one when the test ran across midnight.
    assert date in Enum.map([started, DateTime.utc_now()], &Localized.date(&1, :yMMMd))
    refute has_element?(view, "#document-stats", "Page Views")

    assert view
           |> element("#document-stats")
           |> render()
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("[data-role=kpi]")
           |> Enum.count() == 4

    create_workspace!(site_id: site.id)
    settle(view)

    assert figure(view, "documents") == {"2", "+2 this week"}
  end

  test "a figure whose records the admin cannot read is left out", %{conn: conn} do
    site = master_site()
    create_workspace!(site_id: site.id)

    writer =
      create_user_with_permissions!(["admin:dashboard:document:workspace"], site_id: site.id)

    {:ok, view, _html} = live(log_in(conn, writer), "/admin/dashboard/document")
    render_async(view, 5_000)

    assert figure(view, "documents") == {"1", "+1 this week"}
    assert has_element?(view, "#document-stat-contributors")
    assert has_element?(view, "#document-stat-last-updated")
    refute has_element?(view, "#document-stat-completion")
  end

  # A PAGE'S FIRST RENDER IS A PLAIN REQUEST that no socket ever follows up in the same process, so a
  # subscription made there is a topic left on a process that nothing will unsubscribe from. Only the
  # connected LiveView holds the page's topics.
  describe "the admin pages subscribe to their resource's topics only once connected" do
    for {prefix, label} <- [
          {"workspace", "document dashboard"},
          {"issue", "issues"},
          {"note_draft", "note drafts"},
          {"section_draft", "section drafts"},
          {"tag", "tags"},
          {"workspace_version", "workspace versions"}
        ] do
      test "#{label}: the first render holds none, the connected view holds them", %{conn: conn} do
        site = master_site()
        workspace = create_workspace!(site_id: site.id)

        path =
          case unquote(prefix) do
            "workspace" -> "/admin/dashboard/document"
            "issue" -> "/admin/dashboard/document/issues"
            "note_draft" -> "/admin/dashboard/document/note-drafts"
            "section_draft" -> "/admin/dashboard/document/section-drafts"
            "tag" -> "/admin/dashboard/document/tags"
            "workspace_version" -> "/admin/dashboard/document/workspace-version/#{workspace.id}"
          end

        conn = log_in(conn, create_admin("pubsub-#{unquote(prefix)}@example.com"))
        topic? = &String.starts_with?(&1, unquote(prefix) <> ":")

        assert conn |> get(path) |> html_response(200)
        refute Enum.any?(Registry.keys(MishkaCmsCore.PubSub, self()), topic?)

        {:ok, view, _html} = live(conn, path)
        assert Enum.any?(Registry.keys(MishkaCmsCore.PubSub, view.pid), topic?)
      end
    end
  end

  # THE DRAFT PAGES' BACK LINK is built from the `return_to` the section screens send, which is a
  # version's id. Anything else in the query is not a place to go back to.
  describe "the draft pages' back link" do
    for {page, id} <- [
          {"note-drafts", "note-drafts-back"},
          {"section-drafts", "section-drafts-back"}
        ] do
      test "#{page}: goes back to the version it came from, and to the dashboard otherwise", %{
        conn: conn
      } do
        conn = log_in(conn, create_admin("back-#{unquote(page)}@example.com"))
        page_path = "/admin/dashboard/document/#{unquote(page)}"
        link = "##{unquote(id)}"
        version_id = Ecto.UUID.generate()

        {:ok, view, _html} = live(conn, page_path <> "?return_to=#{version_id}")

        assert has_element?(
                 view,
                 link <> ~s([href="/admin/dashboard/document/sections/#{version_id}"])
               )

        for query <- [
              "?return_to=..%2F..%2Fruntime%2Fpages",
              "?return_to=..",
              "?return_to=#{version_id}%2F..%2Fx",
              "?return_to[a]=1",
              "?return_to[]=1",
              "?return_to=",
              ""
            ] do
          {:ok, view, _html} = live(conn, page_path <> query)

          assert has_element?(view, link <> ~s([href="/admin/dashboard/document"]))
          refute has_element?(view, link <> ~s([href*="sections"]))
        end
      end
    end
  end

  defp figure(view, id) do
    card = view |> element("#document-stat-#{id}") |> render() |> LazyHTML.from_fragment()

    {text(card, "[data-role=kpi-value]"), text(card, "[data-role=kpi-note]")}
  end

  defp text(card, selector),
    do: card |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim() |> unmarked()

  defp archived_issue!(site) do
    issue = create_issue!(site_id: site.id)
    Ash.destroy!(issue, action: :master_destroy, authorize?: false)
    issue
  end

  defp master_site do
    MishkaCmsCore.Runtime.Site
    |> Ash.Query.filter(master == true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> create_site!(name: "localhost", host: "localhost", active: true, master: true)
      site -> site
    end
  end

  defp star_permission do
    case Permission |> Ash.Query.filter(name == "*") |> Ash.read_one(authorize?: false) do
      {:ok, nil} ->
        Permission
        |> Ash.Changeset.for_create(:create, %{name: "*"}, authorize?: false)
        |> Ash.create!()

      {:ok, permission} ->
        permission
    end
  end

  # The issues are a stream: what it held while the installer was drawn instead would never come
  # back, so the panel closes with the dashboard and opens again with a fresh read.
  test "the issues panel shows its issues again after the installer was opened and put away", %{
    conn: conn
  } do
    issue = create_issue!(site_id: master_site().id)

    {:ok, view, _html} =
      live(log_in(conn, create_admin("docgate@example.com")), "/admin/dashboard/document")

    view |> element("#toggle-issues-btn") |> render_click()
    render_async(view, 5_000)
    assert has_element?(view, "#issues-#{issue.id}")

    render_hook(view, "extension_open", %{})
    refute has_element?(view, "#toggle-issues-btn")
    render_hook(view, "extension_skip", %{})

    assert has_element?(view, ~s(#toggle-issues-btn[aria-expanded="false"]))

    view |> element("#toggle-issues-btn") |> render_click()
    render_async(view, 5_000)
    assert has_element?(view, "#issues-#{issue.id}")
  end

  describe "the site of a workspace card" do
    setup do
      other = create_site!()
      here = create_workspace!(site_id: master_site().id, name: "Same name")
      there = create_workspace!(site_id: other.id, name: "Same name")
      %{other: other, here: here, there: there}
    end

    defp site_chips(view, workspace) do
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(~s([id$="#{workspace.id}"] [data-testid="document-card-site"]))
      |> Enum.map(&String.trim(LazyHTML.text(&1)))
    end

    test "names each card's site for a master reading every site", %{
      conn: conn,
      other: other,
      here: here,
      there: there
    } do
      {:ok, view, _html} =
        live(log_in(conn, create_admin("docsites@example.com")), "/admin/dashboard/document")

      render_async(view, 5_000)

      assert site_chips(view, here) == [master_site().name]
      assert site_chips(view, there) == [other.name]
    end

    test "is not drawn for a site's own admin, who sees only that site", %{
      conn: conn,
      here: here,
      there: there
    } do
      tenant = create_user_with_permissions!(["*"], site_id: master_site().id)

      {:ok, view, _html} =
        live(log_in(conn, tenant, false), "/admin/dashboard/document")

      render_async(view, 5_000)

      assert has_element?(view, ~s([data-role^="wscard"][id$="#{here.id}"]))
      refute has_element?(view, ~s([id$="#{there.id}"]))
      assert site_chips(view, here) == []
    end
  end

  defp create_admin(email) do
    {:ok, user} =
      User
      |> Ash.Changeset.for_create(
        :register_with_password,
        %{email: email, password: @password, password_confirmation: @password},
        authorize?: false
      )
      |> Ash.create()

    UserPermission
    |> Ash.Changeset.for_create(:assign, %{}, authorize?: false)
    |> Ash.Changeset.force_change_attribute(:user_id, user.id)
    |> Ash.Changeset.force_change_attribute(:permission_id, star_permission().id)
    |> Ash.create!(authorize?: false)

    user
  end

  defp log_in(conn, user, master_mode \\ true) do
    conn
    |> Plug.Test.init_test_session(%{})
    |> Plug.Conn.put_session(:master_mode, master_mode)
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
  end
end
