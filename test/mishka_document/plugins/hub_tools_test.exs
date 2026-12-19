# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.HubToolsTest do
  @moduledoc """
  Why a stranger with no sign-in reads no more of the documentation than a visitor of its pages
  (`MishkaDocument.Plugins.HubTools`): each declaration holds what the CMS hub asks of a tool a
  stranger may call (a read that is not `multitenancy :bypass`, a filter that does not name the
  actor, at least one field, each a public one), and a read made the way the hub makes it for
  nobody (no actor, the site as tenant, `authorize?: true`) answers only the active documents and
  the published pages of them: never a page of a draft or archived version or document, a
  private (locked) document or page, nor another site's.

  The hub is not a dependency of the documentation, so the read here is the hub's own, written
  out.
  """
  use MishkaDocument.DataCase, async: false

  import MishkaDocument.Test.Factory

  alias MishkaDocument.Plugins.HubTools
  alias MishkaDocument.{Section, Workspace}

  @moduletag :capture_log

  @nobody %{shared: %{hub: %{open: true, client_id: nil, read_only: true, approved: false}}}

  defp as_nobody(tool, site, named, args \\ %{}) do
    tool.resource
    |> Ash.Query.new()
    |> Ash.Query.select(tool.open_fields)
    |> Ash.Query.for_read(tool.action, args,
      actor: nil,
      tenant: site.id,
      authorize?: true,
      context: @nobody
    )
    |> Ash.Query.do_filter(named)
  end

  defp list(name, site, args \\ %{}) do
    case Ash.read!(as_nobody(tool!(name), site, [], args), page: [limit: 20, offset: 0]) do
      %{results: rows} -> rows
      rows -> rows
    end
  end

  defp one(name, site, named), do: Ash.read_one!(as_nobody(tool!(name), site, named))

  defp tool!(name), do: Enum.find(HubTools.tools(), &(&1.name == name)) || flunk(name)

  defp ids(rows), do: rows |> Enum.map(& &1.id) |> Enum.sort()

  defp version!(site, document, status),
    do:
      create_workspace_version!(
        site_id: site.id,
        workspace_id: document.id,
        status: status,
        published_at: ~U[2026-03-01 00:00:00Z]
      )

  defp page!(site, version, attrs \\ []),
    do:
      create_section!(
        [
          site_id: site.id,
          workspace_version_id: version.id,
          content: "<p>Read me</p>",
          content_review_status: :approved,
          technical_review_status: :approved
        ] ++ attrs
      )

  describe "each declaration" do
    test "is a read the hub may open to anyone, with only public fields" do
      for tool <- HubTools.tools() do
        action = Ash.Resource.Info.action(tool.resource, tool.action)

        assert match?(%{type: :read}, action), tool.name
        refute Map.get(action, :multitenancy) == :bypass, tool.name
        refute Ash.Expr.template_references_actor?(action.filter), tool.name
        assert tool.open_to == :anyone
        assert tool.open_fields != [], tool.name
        assert tool.name =~ ~r/^[a-z0-9_]+([:.][a-z0-9_]+)+$/

        for field <- tool.open_fields ++ tool.get_by do
          assert Ash.Resource.Info.public_attribute(tool.resource, field),
                 "#{tool.name} names #{field}, which is not a public attribute"
        end

        public_args = for %{public?: true, name: name} <- action.arguments, do: name
        assert tool.open_args -- public_args == [], tool.name
      end
    end

    test "the lists take a language a stranger may send, the reads of one record none" do
      for tool <- HubTools.tools() do
        expected = if String.ends_with?(tool.name, "public_list"), do: [:language], else: []
        assert tool.open_args == expected, tool.name
      end
    end

    test "never hands out a lock, a review state or a schema" do
      for tool <- HubTools.tools() do
        hidden = [:permissions, :content_review_status, :technical_review_status, :schema]
        assert tool.open_fields -- hidden == tool.open_fields, tool.name
      end
    end

    test "is what the plugin adds to the event, after what was there" do
      {:reply, %{tools: tools}} = HubTools.call(%{tools: [%{name: "other.tool"}]})
      assert [%{name: "other.tool"} | rest] = tools
      assert rest == HubTools.tools()
      assert {:reply, %{}} = HubTools.call(%{})
    end
  end

  describe "a stranger reads" do
    setup do
      site = create_site!(active: true)
      other = create_site!(active: true)

      public = create_workspace!(site_id: site.id, skip_version: true, status: :active)
      stable = version!(site, public, :stable)
      private = create_workspace!(site_id: site.id, skip_version: true, status: :active)

      private =
        private
        |> Ash.Changeset.for_update(:update, %{permissions: ["members:read"]},
          tenant: site.id,
          authorize?: false
        )
        |> Ash.update!()

      draft_doc = create_workspace!(site_id: site.id, skip_version: true, status: :draft)
      elsewhere = create_workspace!(site_id: other.id, skip_version: true, status: :active)

      pages = %{
        published: page!(site, stable),
        draft_version: page!(site, version!(site, public, :draft)),
        locked: page!(site, stable, permissions: ["members:read"]),
        unreviewed: page!(site, stable, technical_review_status: :pending),
        private_doc: page!(site, version!(site, private, :stable)),
        draft_doc: page!(site, version!(site, draft_doc, :stable)),
        elsewhere: page!(other, version!(other, elsewhere, :stable))
      }

      %{site: site, public: public, private: private, draft_doc: draft_doc, pages: pages}
    end

    test "the active documents that are not locked", ctx do
      assert ids(list("document:workspace:public_list", ctx.site)) == [ctx.public.id]

      assert %Workspace{} = one("document:workspace:public_get", ctx.site, slug: ctx.public.slug)

      for kept <- [ctx.private, ctx.draft_doc] do
        assert one("document:workspace:public_get", ctx.site, slug: kept.slug) == nil
      end
    end

    test "the published pages only, and one of them by its id", %{site: site, pages: pages} do
      assert ids(list("document:section:public_list", site)) == [pages.published.id]

      assert %Section{} = one("document:section:public_get", site, id: pages.published.id)

      for kept <- Map.keys(pages) -- [:published] do
        page = Map.fetch!(pages, kept)
        assert one("document:section:public_get", site, id: page.id) == nil, "#{kept} was found"
      end
    end

    test "only the fields it names, and the id", %{site: site, pages: pages} do
      [page] = list("document:section:public_list", site)
      assert %Ash.NotLoaded{} = page.permissions
      assert %Ash.NotLoaded{} = page.content_review_status
      assert {page.id, page.title} == {pages.published.id, pages.published.title}
    end
  end

  describe "a stranger picks the language of a list" do
    setup do
      %{site: create_site!(active: true)}
    end

    test "the documents of that language only, and every language with none given", %{site: site} do
      en =
        create_workspace!(site_id: site.id, skip_version: true, status: :active, language: "en")

      de =
        create_workspace!(site_id: site.id, skip_version: true, status: :active, language: "de")

      assert ids(list("document:workspace:public_list", site, %{language: "de"})) == [de.id]
      assert ids(list("document:workspace:public_list", site, %{language: "en"})) == [en.id]
      assert ids(list("document:workspace:public_list", site)) == ids([en, de])
      assert list("document:workspace:public_list", site, %{language: "fr"}) == []
    end

    test "the pages of that language only, and never an unpublished one", %{site: site} do
      document = create_workspace!(site_id: site.id, skip_version: true, status: :active)
      stable = version!(site, document, :stable)
      en = page!(site, stable, language: "en")
      de = page!(site, stable, language: "de")
      draft = page!(site, version!(site, document, :draft), language: "de")

      assert ids(list("document:section:public_list", site, %{language: "de"})) == [de.id]
      assert ids(list("document:section:public_list", site, %{language: "en"})) == [en.id]
      assert ids(list("document:section:public_list", site)) == ids([en, de])
      refute draft.id in ids(list("document:section:public_list", site, %{language: "de"}))
    end
  end
end
