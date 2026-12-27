# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.FormWindowsTest do
  @moduledoc """
  The add and edit window of every dashboard list, of a section's note and of an issue's comment
  (`MishkaDocumentWeb.Live.Admin.Dashboard.FormWindow`): its close button, Escape and the
  form's Cancel close it at once while its form holds nothing new, and ask "Discard your changes?"
  once something is typed. A link, or the browser's Back, that would leave the page asks the same.
  """
  use MishkaDocument.ConnCase

  import Phoenix.LiveViewTest
  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Accounts.{Permission, User, UserPermission}
  alias MishkaCmsCore.Runtime.States.SiteState

  alias MishkaDocument.{
    Issue,
    IssueComment,
    Note,
    NoteDraft,
    Section,
    SectionDraft,
    Tag,
    Workspace,
    WorkspaceVersion
  }

  alias MishkaGervaz.Resource.Info.Form, as: FormInfo

  @password "Password123!"
  @await 5_000
  @dashboard "/admin/dashboard/document"
  @question "#admin-question-dialog"

  @pages [
    {Workspace, "", "#add-workspace-btn", "workspace-form-modal", "name"},
    {WorkspaceVersion, "/workspace-version/:workspace", "#add-workspace-version-btn",
     "workspace-version-form-modal", "version_name"},
    {Section, "/sections/:version", "[id$=-add][phx-click*=section-form-modal]",
     "section-form-modal", "title"},
    {SectionDraft, "/section-drafts", "#add-section-draft-btn", "section-draft-form-modal",
     "title"},
    {NoteDraft, "/note-drafts", "#add-note-draft-btn", "note-draft-form-modal", "title"},
    {Tag, "/tags", "#add-document-tag-btn", "document-tag-form-modal", "name"},
    {Issue, "/issues", "#add-issue-btn", "issue-form-modal", "title"}
  ]

  setup %{conn: conn} do
    SiteState.clear()
    :persistent_term.put(:mishka_installed, true)
    on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

    n = System.unique_integer([:positive])
    home = create_site!(name: "localhost", host: "localhost", active: true, master: true)
    site = create_site!(name: "Windows #{n}", host: "windows-#{n}.localhost", active: true)

    for site <- [home, site],
        do: site |> Map.take([:id, :name, :host, :priority, :active, :master]) |> SiteState.save()

    for %{id: id} <- [home, site],
        do: :ok = MishkaCmsCore.Install.Extensions.mark_installed!(id, :mishka_document, "test")

    workspace = create_workspace!(site_id: site.id, skip_version: true, name: "Handbook #{n}")
    version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

    {:ok,
     conn: conn,
     site: site,
     workspace: workspace,
     version: version,
     section: create_section!(site_id: site.id, workspace_version_id: version.id),
     admin: admin!("windows-#{n}@example.com", site.id),
     master: admin!("windows-master-#{n}@example.com")}
  end

  defp admin!(email, site_id \\ nil) do
    user =
      User
      |> Ash.Changeset.for_create(
        :register_with_password,
        %{email: email, password: @password, password_confirmation: @password},
        authorize?: false,
        tenant: site_id
      )
      |> Ash.create!()

    permission =
      Permission
      |> Ash.Changeset.for_create(:create, %{name: "*"}, authorize?: false)
      |> Ash.create!(upsert?: true, upsert_identity: :unique_name)

    UserPermission
    |> Ash.Changeset.for_create(:assign, %{}, authorize?: false)
    |> Ash.Changeset.force_change_attribute(:user_id, user.id)
    |> Ash.Changeset.force_change_attribute(:permission_id, permission.id)
    |> Ash.create!(authorize?: false)

    user
  end

  defp at(path, ctx) do
    path
    |> String.replace(":workspace", ctx.workspace.id)
    |> String.replace(":version", ctx.version.id)
  end

  defp visit(ctx, path), do: visit(ctx.conn, ctx.admin, ctx.site.host, path)

  defp visit(conn, user, host, path) do
    {:ok, view, _html} =
      conn
      |> Map.put(:host, host)
      |> Map.update!(:req_headers, &[{"host", host} | List.keydelete(&1, "host", 0)])
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)
      |> live(@dashboard <> path)

    render_async(view, @await)
    view
  end

  defp press(view, selector) do
    view |> element(selector) |> render_click()
    render_async(view, @await)
    view
  end

  defp type(view, resource, field, value) do
    view
    |> form(form(resource), %{"form" => %{field => value}})
    |> render_change(%{"_target" => ["form", field]})

    render_async(view, @await)
    view
  end

  defp escape(view, window) do
    view |> element("##{window}-panel") |> render_keydown(%{"key" => "Escape"})
    render(view)
    view
  end

  defp form(resource), do: "##{FormInfo.component_id(resource)}-form"
  defp close_button(window), do: "##{window}-close"

  defp cancel(view, window) do
    view |> element(~s(##{window} [phx-click*='"event":"cancel"'])) |> render_click()
    render_async(view, @await)
    render(view)
    view
  end

  defp typed(view, resource, field) do
    box = "#{form(resource)} [name='form[#{field}]']"
    html = view |> element(box) |> render() |> LazyHTML.from_fragment()

    case LazyHTML.attribute(html, "value") do
      [value] -> value
      [] -> html |> LazyHTML.text() |> String.trim()
    end
  end

  # Hiding a window is JS the page pushes over the `gervaz:exec-js` bridge; it starts by letting the
  # presses through, which showing one does not.
  defp assert_hides(view, window),
    do:
      assert_push_event(view, "gervaz:exec-js", %{target: ^window, js: "[[\"add_class\"" <> _js})

  defp refute_hides(view, window),
    do:
      refute_push_event(
        view,
        "gervaz:exec-js",
        %{target: ^window, js: "[[\"add_class\"" <> _js},
        0
      )

  for {resource, path, add, window, field} <- @pages do
    describe "the add window of #{path}" do
      @resource resource
      @path path
      @add add
      @window window
      @field field

      test "closes at once while nothing is typed", ctx do
        view = ctx |> visit(at(@path, ctx)) |> press(@add) |> press(close_button(@window))

        refute has_element?(view, @question)
        assert_hides(view, @window)

        view |> press(@add) |> escape(@window)

        refute has_element?(view, @question)
        assert_hides(view, @window)
      end

      test "asks before what was typed is lost, by the close button and by Escape", ctx do
        view =
          ctx |> visit(at(@path, ctx)) |> press(@add) |> type(@resource, @field, "Half typed")

        press(view, close_button(@window))
        assert has_element?(view, @question, "Discard your changes?")

        press(view, "#{@question} [phx-click=question_cancel]")
        refute has_element?(view, @question)
        assert typed(view, @resource, @field) == "Half typed"

        escape(view, @window)
        assert has_element?(view, @question, "Discard your changes?")
        refute_hides(view, @window)

        view |> element(@question) |> render_submit()
        refute has_element?(view, @question)
        assert_hides(view, @window)

        press(view, @add)
        assert typed(view, @resource, @field) == ""
      end

      test "its Cancel closes at once while nothing is typed, and asks once something is", ctx do
        view = ctx |> visit(at(@path, ctx)) |> press(@add) |> cancel(@window)

        refute has_element?(view, @question)
        assert_hides(view, @window)

        view |> press(@add) |> type(@resource, @field, "Half typed") |> cancel(@window)

        assert has_element?(view, @question, "Discard your changes?")
        refute_hides(view, @window)

        press(view, "#{@question} [phx-click=question_cancel]")
        assert typed(view, @resource, @field) == "Half typed"

        cancel(view, @window)
        view |> element(@question) |> render_submit()
        render(view)
        refute has_element?(view, @question)
        assert_hides(view, @window)

        press(view, @add)
        assert typed(view, @resource, @field) == ""
      end
    end
  end

  test "a master is asked as a site's admin is", ctx do
    view =
      ctx.conn
      |> visit(ctx.master, "localhost", "")
      |> press("#add-workspace-btn")
      |> type(Workspace, "name", "Half typed")
      |> escape("workspace-form-modal")

    assert has_element?(view, @question, "Discard your changes?")
  end

  test "an edit is asked about, and opens again as it was saved", ctx do
    tag = create_document_tag!(site_id: ctx.site.id, name: "Saved")
    edit = ~s([phx-click*="#{tag.id}"][phx-click*='"event":"edit"'])

    view =
      ctx
      |> visit("/tags")
      |> press(edit)
      |> type(Tag, "name", "Renamed")
      |> press(close_button("document-tag-form-modal"))

    view |> element(@question) |> render_submit()
    press(view, edit)

    assert typed(view, Tag, "name") == "Saved"
  end

  test "Cancel of an edit asks, and it opens again as it was saved", ctx do
    tag = create_document_tag!(site_id: ctx.site.id, name: "Saved")
    edit = ~s([phx-click*="#{tag.id}"][phx-click*='"event":"edit"'])

    view =
      ctx
      |> visit("/tags")
      |> press(edit)
      |> type(Tag, "name", "Renamed")
      |> cancel("document-tag-form-modal")

    assert has_element?(view, @question, "Discard your changes?")

    view |> element(@question) |> render_submit()
    press(view, edit)

    assert typed(view, Tag, "name") == "Saved"
  end

  test "a version's Clone asks, though nothing typed on it asks nothing", ctx do
    clone = ~s(button[phx-value-event="clone"][phx-value-values*="#{ctx.version.id}"])
    window = "workspace-version-form-modal"
    path = at("/workspace-version/:workspace", ctx)

    view = ctx |> visit(path) |> press(clone) |> press(close_button(window))
    refute has_element?(view, @question)
    assert_hides(view, window)

    view |> press(clone) |> type(WorkspaceVersion, "version_name", "Half typed") |> escape(window)
    assert has_element?(view, @question, "Discard your changes?")
    refute_hides(view, window)

    view |> element(@question) |> render_submit()
    assert_hides(view, window)
    press(view, clone)
    assert typed(view, WorkspaceVersion, "version_name") == ""
  end

  test "the window of a section's note asks, and is gone after Discard", ctx do
    add =
      ~s(button[phx-click="custom_event"][phx-value-event="manage_notes"][phx-value-values*="#{ctx.section.id}"])

    ctx
    |> visit("/sections/#{ctx.version.id}")
    |> press(add)
    |> assert_asks(Note, "title", "note-form-modal")
  end

  test "the window of an issue's comment asks, and is gone after Discard", ctx do
    issue = create_issue!(site_id: ctx.site.id, section_id: ctx.section.id)

    ctx
    |> visit("/issues")
    |> press(~s(button[phx-click="expand_row"][phx-value-id="#{issue.id}"]))
    |> press(~s(button[phx-click="add_comment"][phx-value-issue-id="#{issue.id}"]))
    |> assert_asks(IssueComment, "content", "issue-comment-form-modal")
  end

  defp assert_asks(view, resource, field, window) do
    view |> type(resource, field, "Half typed") |> escape(window)
    assert has_element?(view, @question, "Discard your changes?")

    press(view, "#{@question} [phx-click=question_cancel]")
    assert typed(view, resource, field) == "Half typed"

    press(view, close_button(window))
    press(view, "#{@question} [phx-click=question_cancel]")
    cancel(view, window)
    view |> element(@question) |> render_submit()
    render(view)
    refute has_element?(view, "##{window}")
  end

  describe "leaving the page" do
    test "the guard is armed only while the form holds changes and nothing is asked", ctx do
      view = ctx |> visit("/tags") |> press("#add-document-tag-btn")
      assert has_element?(view, "#document-leave-guard[phx-hook=PbLeaveGuard][data-armed=false]")

      type(view, Tag, "name", "Half typed")
      assert has_element?(view, "#document-leave-guard[data-armed=true]")

      press(view, close_button("document-tag-form-modal"))
      assert has_element?(view, "#document-leave-guard[data-armed=false][data-asking=true]")
    end

    test "a link asks first, and is opened by Discard", ctx do
      view =
        ctx |> visit("/tags") |> press("#add-document-tag-btn") |> type(Tag, "name", "Half typed")

      view |> element("#document-leave-guard") |> render_hook("leaving", %{"to" => @dashboard})
      assert has_element?(view, @question, "Discard your changes?")

      view |> element(@question) |> render_submit()
      assert_redirect(view, @dashboard)
    end

    test "the browser's Back is taken by Discard", ctx do
      view =
        ctx |> visit("/tags") |> press("#add-document-tag-btn") |> type(Tag, "name", "Half typed")

      back = %{"to" => @dashboard, "step" => true, "patch" => false}
      view |> element("#document-leave-guard") |> render_hook("leaving", back)
      refute_push_event(view, "pb:leave-step", %{}, 0)

      view |> element(@question) |> render_submit()
      assert_push_event(view, "pb:leave-step", %{})
    end

    test "with nothing typed it goes at once", ctx do
      view = visit(ctx, "/tags")
      view |> element("#document-leave-guard") |> render_hook("leaving", %{"to" => @dashboard})

      assert_redirect(view, @dashboard)
    end

    test "an address of another site is not opened", ctx do
      view = visit(ctx, "/tags")

      for to <- ["//evil.com", "/\\evil.com", "https://evil.com"],
          do: view |> element("#document-leave-guard") |> render_hook("leaving", %{"to" => to})

      assert has_element?(view, "#add-document-tag-btn")
    end
  end
end
