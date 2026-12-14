# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Agent.ActionsTest do
  @moduledoc """
  The documentation's agent actions run through the maps `MishkaDocument.Plugins.AgentActions`
  declares, the way the CMS hub runs them: a site admin runs `action` on its own site's tenant, a
  master runs `master_action` with no tenant on any site. A site admin is refused another site, and
  a user without the area is refused everything.

  The documents' figures (`document:workspace:stats`, `MishkaDocument.Resources.Actions.Stats`) are
  the dashboard's, read for one site or for all of them.
  """
  use MishkaDocument.DataCase, async: false

  alias MishkaCmsCore.Agent.Actions
  alias MishkaDocument.Plugins.AgentActions
  alias MishkaDocument.TestEndpoint

  @areas ["admin:dashboard:document:*"]

  setup do
    site = create_site!()
    other = create_site!()

    %{
      site: site,
      other: other,
      admin: create_user_with_permissions!(@areas, site_id: site.id),
      other_admin: create_user_with_permissions!(@areas, site_id: other.id),
      master: create_user_with_permissions!(@areas),
      nobody: create_user!(site_id: site.id)
    }
  end

  describe "document:issue:mark_resolved" do
    setup %{site: site, other: other} do
      %{
        map: declared!("document:issue:mark_resolved"),
        issue: create_issue!(site_id: site.id),
        foreign: create_issue!(site_id: other.id)
      }
    end

    test "a site admin resolves its own site's issue, and its readers hear of it", ctx do
      topic = "issue:#{ctx.site.id}:updated"
      issue_id = ctx.issue.id
      TestEndpoint.subscribe(topic)

      assert {:ok, %{status: :resolved}} =
               run(ctx.map, :action, ctx.issue, actor: ctx.admin, tenant: ctx.site.id)

      assert_receive %Phoenix.Socket.Broadcast{topic: ^topic, payload: %{data: %{id: ^issue_id}}}
    end

    test "a site admin is refused another site's issue", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               run(ctx.map, :action, ctx.foreign, actor: ctx.admin, tenant: ctx.other.id)

      assert {:error, _not_its_site} =
               run(ctx.map, :action, ctx.foreign, actor: ctx.admin, tenant: ctx.site.id)

      assert unchanged?(ctx.foreign)
    end

    test "a user without the section area is refused", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               run(ctx.map, :action, ctx.issue, actor: ctx.nobody, tenant: ctx.site.id)

      assert unchanged?(ctx.issue)
    end

    test "a master resolves an issue of any site", ctx do
      assert ctx.map.master_action == nil

      assert {:ok, %{status: :resolved}} =
               run(ctx.map, :action, ctx.foreign, actor: ctx.master, tenant: ctx.other.id)
    end
  end

  describe "document:tag:update" do
    setup %{site: site, other: other} do
      %{
        map: declared!("document:tag:update"),
        tag: create_document_tag!(site_id: site.id),
        foreign: create_document_tag!(site_id: other.id)
      }
    end

    test "is asked first, since readers see a tag", %{map: map} do
      assert %{rule: :ask, master_action: :master_update, open_to: :staff} = map
    end

    test "a site admin renames its own site's tag", ctx do
      assert {:ok, %{name: "Renamed"}} =
               run(ctx.map, :action, ctx.tag, %{name: "Renamed"},
                 actor: ctx.admin,
                 tenant: ctx.site.id
               )
    end

    test "a site admin is refused another site's tag, and a user without the area every tag",
         ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               run(ctx.map, :action, ctx.foreign, %{name: "Taken"},
                 actor: ctx.admin,
                 tenant: ctx.other.id
               )

      assert {:error, %Ash.Error.Forbidden{}} =
               run(ctx.map, :action, ctx.tag, %{name: "Taken"},
                 actor: ctx.nobody,
                 tenant: ctx.site.id
               )

      assert unchanged?(ctx.foreign)
      assert unchanged?(ctx.tag)
    end

    test "a master renames any site's tag through the master twin", ctx do
      assert {:ok, %{name: "Renamed", site_id: site_id}} =
               run(ctx.map, :master_action, as_master(ctx.foreign), %{name: "Renamed"},
                 actor: ctx.master
               )

      assert site_id == ctx.other.id
    end

    test "a site admin cannot run the master twin", ctx do
      assert {:error, _master_only} =
               run(ctx.map, :master_action, as_master(ctx.tag), %{name: "Renamed"},
                 actor: ctx.admin
               )

      assert unchanged?(ctx.tag)
    end
  end

  describe "document:issue:read" do
    setup %{site: site, other: other} do
      %{
        map: declared!("document:issue:read"),
        issue: create_issue!(site_id: site.id),
        foreign: create_issue!(site_id: other.id)
      }
    end

    test "a site admin reads its own site's issues and no other's", ctx do
      assert {:ok, issues} = read(ctx.map, :action, actor: ctx.admin, tenant: ctx.site.id)
      assert ids(issues) == [ctx.issue.id]

      assert {:error, %Ash.Error.Forbidden{}} =
               read(ctx.map, :action, actor: ctx.admin, tenant: ctx.other.id)
    end

    test "a user without the section area reads none", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               read(ctx.map, :action, actor: ctx.nobody, tenant: ctx.site.id)
    end

    test "a master reads every site's issues through the master twin", ctx do
      assert {:ok, issues} = read(ctx.map, :master_action, actor: ctx.master)
      assert MapSet.subset?(MapSet.new([ctx.issue.id, ctx.foreign.id]), MapSet.new(ids(issues)))
    end
  end

  describe "document:workspace:stats" do
    setup %{site: site, other: other} do
      writer = create_user_with_permissions!(@areas, site_id: site.id)

      [first | _] =
        for {site, pages} <- [{site, 2}, {other, 1}] do
          workspace = create_workspace!(site_id: site.id, skip_version: true)
          version = create_workspace_version!(workspace_id: workspace.id, site_id: site.id)

          for n <- 1..pages do
            create_section!(site_id: site.id, workspace_version_id: version.id, slug: "page-#{n}")
          end
          |> hd()
        end

      first
      |> Ash.Changeset.for_update(:update, %{title: "Edited"},
        actor: writer,
        tenant: site.id,
        authorize?: false
      )
      |> Ash.update!()

      %{map: declared!("document:workspace:stats")}
    end

    test "is declared with its master twin and a summary of its own", %{map: map} do
      assert %{action: :stats, master_action: :master_stats, type: :action, rule: nil} = map
      assert map.summary =~ "figures"
    end

    test "a site admin reads its own site's figures", ctx do
      assert {:ok, figures} = stats(ctx.map, :action, actor: ctx.admin, tenant: ctx.site.id)

      assert %{total: 1, added: 1, updated_at: %DateTime{}} = figures.documents
      assert %{total: 2, approved: 0, updated_at: %DateTime{}} = figures.pages
      assert %{total: 1, active: 1} = figures.contributors
    end

    test "a site admin is refused another site, and a user without an area is refused", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               stats(ctx.map, :action, actor: ctx.admin, tenant: ctx.other.id)

      assert {:error, %Ash.Error.Forbidden{}} =
               stats(ctx.map, :action, actor: ctx.nobody, tenant: ctx.site.id)

      assert {:error, _master_only} = stats(ctx.map, :master_action, actor: ctx.admin)
    end

    test "a master reads every site's figures, or one site's", ctx do
      assert {:ok, every} = stats(ctx.map, :master_action, actor: ctx.master)
      assert every.documents.total >= 2
      assert every.pages.total >= 3
      assert every.contributors.total >= 1

      assert {:ok, other} = stats(ctx.map, :action, actor: ctx.master, tenant: ctx.other.id)
      assert %{total: 1, added: 1} = other.documents
      assert %{total: 1, approved: 0} = other.pages
      assert %{total: 0, active: 0} = other.contributors
    end

    test "a figure the admin's area does not reach is nil, and events count only for its area",
         ctx do
      workspace_admin =
        create_user_with_permissions!(["admin:dashboard:document:workspace"],
          site_id: ctx.site.id
        )

      assert {:ok, figures} =
               stats(ctx.map, :action, actor: workspace_admin, tenant: ctx.site.id)

      assert %{total: 1} = figures.documents
      assert figures.pages == nil
      assert %{total: 0} = figures.contributors
    end
  end

  defp declared!(name) do
    AgentActions
    |> Actions.actions()
    |> Enum.find(&(&1.name == name))
    |> tap(&assert(&1, "#{name} is not declared"))
  end

  defp run(map, twin, record, input \\ %{}, opts) do
    record
    |> Ash.Changeset.for_update(Map.fetch!(map, twin), input, opts)
    |> Ash.update()
  end

  # A master reads the row with no tenant before it acts on it, as the admin's master forms do.
  defp as_master(%resource{id: id}),
    do: Ash.get!(resource, id, action: :master_get, authorize?: false)

  defp read(map, twin, opts) do
    map.resource
    |> Ash.Query.for_read(Map.fetch!(map, twin), %{}, opts)
    |> Ash.read()
  end

  defp stats(map, twin, opts) do
    map.resource
    |> Ash.ActionInput.for_action(Map.fetch!(map, twin), %{}, opts)
    |> Ash.run_action()
  end

  defp unchanged?(%resource{id: id, site_id: site_id} = record) do
    resource
    |> Ash.get!(id, tenant: site_id, authorize?: false)
    |> Map.take([:name, :status, :updated_at])
    |> Kernel.==(Map.take(record, [:name, :status, :updated_at]))
  end

  defp ids(%{results: records}), do: ids(records)
  defp ids(records), do: Enum.map(records, & &1.id)
end
