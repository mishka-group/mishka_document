# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Agent.RegenerateShareCardTest do
  @moduledoc """
  The Regenerate button of a document's and a page's Share image field as an action
  (`:regenerate_share_card` and its `:master_` twin), the way an agent reaches it through
  `MishkaDocument.Plugins.AgentActions`: a site's admin draws its own site's cards again (a forced
  look on the share-card queue), a record readers cannot open shows no card, a user without the
  area or another site's admin is refused, and a master runs the twin.
  """
  use MishkaDocument.DataCase, async: false
  use Oban.Testing, repo: MishkaDocument.Repo

  alias MishkaCmsCore.Agent.Actions
  alias MishkaCmsCore.Runtime.Workers.ShareCardRefreshWorker
  alias MishkaDocument.{Section, Workspace}

  @areas ["admin:dashboard:document:*"]

  setup do
    site = create_site!(active: true)
    other = create_site!(active: true)

    workspace =
      create_workspace!(site_id: site.id, status: :active, slug: "guide", skip_version: true)

    version =
      create_workspace_version!(
        workspace_id: workspace.id,
        site_id: site.id,
        status: :stable,
        is_latest_for_version: true,
        published_at: ~U[2026-01-01 00:00:00Z]
      )

    section =
      create_section!(
        site_id: site.id,
        workspace_version_id: version.id,
        slug: "start",
        content_review_status: :approved,
        technical_review_status: :approved
      )

    %{
      site: site,
      workspace: workspace,
      section: section,
      admin: create_user_with_permissions!(@areas, site_id: site.id),
      other_admin: create_user_with_permissions!(@areas, site_id: other.id),
      nobody: create_user!(site_id: site.id),
      master: create_user_with_permissions!(@areas)
    }
  end

  defp run(resource, action, field, id, actor, opts) do
    resource
    |> Ash.ActionInput.for_action(action, %{field => id}, Keyword.put(opts, :actor, actor))
    |> Ash.run_action()
  end

  defp forced_looks,
    do: for(job <- all_enqueued(worker: ShareCardRefreshWorker), job.args["force"], do: job.args)

  test "is a tool of a document and of a page, with its master twin" do
    tools = Map.new(Actions.actions(MishkaDocument.Plugins.AgentActions), &{&1.name, &1})

    for resource <- ~w(workspace section) do
      assert %{action: :regenerate_share_card, master_action: :master_regenerate_share_card} =
               tools["document:#{resource}:regenerate_share_card"]
    end
  end

  describe "a site's admin" do
    test "draws the card of its document and of its page again, as forced looks", ctx do
      assert {:ok, %{queued: true, card: "docs:document"}} =
               run(Workspace, :regenerate_share_card, :workspace_id, ctx.workspace.id, ctx.admin,
                 tenant: ctx.site.id
               )

      assert {:ok, %{queued: true, card: "docs:page"}} =
               run(Section, :regenerate_share_card, :section_id, ctx.section.id, ctx.admin,
                 tenant: ctx.site.id
               )

      assert length(forced_looks()) == 2
    end

    test "is told a document that is not active shows no card, and nothing is queued", ctx do
      draft = create_workspace!(site_id: ctx.site.id, status: :draft, skip_version: true)

      assert {:error, %Ash.Error.Invalid{}} =
               run(Workspace, :regenerate_share_card, :workspace_id, draft.id, ctx.admin,
                 tenant: ctx.site.id
               )

      assert forced_looks() == []
    end

    test "is refused another site's record and the master twin", ctx do
      assert {:error, _refused} =
               run(
                 Workspace,
                 :regenerate_share_card,
                 :workspace_id,
                 ctx.workspace.id,
                 ctx.other_admin,
                 tenant: ctx.site.id
               )

      assert {:error, _refused} =
               run(
                 Workspace,
                 :master_regenerate_share_card,
                 :workspace_id,
                 ctx.workspace.id,
                 ctx.admin,
                 []
               )

      assert forced_looks() == []
    end
  end

  test "a user without the document area is refused", ctx do
    assert {:error, %Ash.Error.Forbidden{}} =
             run(Section, :regenerate_share_card, :section_id, ctx.section.id, ctx.nobody,
               tenant: ctx.site.id
             )

    assert forced_looks() == []
  end

  describe "a master" do
    test "draws any site's card again through the master twin", ctx do
      assert {:ok, %{queued: true, card: "docs:document"}} =
               run(
                 Workspace,
                 :master_regenerate_share_card,
                 :workspace_id,
                 ctx.workspace.id,
                 ctx.master,
                 []
               )

      assert {:ok, %{queued: true, card: "docs:page"}} =
               run(
                 Section,
                 :master_regenerate_share_card,
                 :section_id,
                 ctx.section.id,
                 ctx.master,
                 []
               )

      assert [%{"site_id" => site_id}, _page] = forced_looks()
      assert site_id == ctx.site.id
    end

    test "is refused the master twin with a tenant", ctx do
      assert {:error, _refused} =
               run(
                 Workspace,
                 :master_regenerate_share_card,
                 :workspace_id,
                 ctx.workspace.id,
                 ctx.master,
                 tenant: ctx.site.id
               )
    end
  end
end
