# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.KnowledgeSourcesTest do
  @moduledoc """
  Why a search of the documentation's pages through Mishka Automation's Knowledge
  (`MishkaDocument.Plugins.KnowledgeSources`) answers no more than a visitor of the site's pages
  reads: the source names a read that exists with the fields it reads, the system's read of it
  (what Knowledge indexes) holds no page whose review is not approved, and the read as the reader
  (what Knowledge asks of every candidate before it answers it) keeps out a page of a draft
  version or document, a page of a locked document, another site's page, and a locked page from
  a reader its lock does not open for, wildcards included.

  Automation is not a dependency of the documentation, so the two reads here are Knowledge's own,
  written out. `async: false`: the site's settings and locks are read from process-global caches.
  """
  use MishkaDocument.DataCase, async: false

  import MishkaDocument.Test.Factory

  require Ash.Query

  alias MishkaDocument.Plugins.KnowledgeSources
  alias MishkaDocument.Section

  @moduletag :capture_log

  @source KnowledgeSources.source()

  defp version!(site, document, status, attrs \\ []),
    do:
      create_workspace_version!(
        [
          site_id: site.id,
          workspace_id: document.id,
          status: status,
          published_at: ~U[2026-03-01 00:00:00Z]
        ] ++ attrs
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

  # Every page Knowledge indexes on `site`: the system's read, as its sweep reads it.
  defp swept(site),
    do:
      Section
      |> Ash.Query.for_read(@source.read, %{}, tenant: site.id, authorize?: false)
      |> Ash.read!(page: false)
      |> ids()

  # Knowledge's read to index: the system's, one record by its id.
  defp indexed(site, page) do
    Section
    |> Ash.Query.for_read(@source.read, %{}, tenant: site.id, authorize?: false)
    |> Ash.Query.filter(id == ^page.id)
    |> Ash.read_one!()
  end

  # Knowledge's read of the candidates as the reader, one page of them.
  defp readable(site, reader, pages) do
    ids = Enum.map(pages, & &1.id)

    Section
    |> Ash.Query.for_read(@source.read, %{}, actor: reader, tenant: site.id)
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read!(page: false)
    |> Enum.map(& &1.id)
    |> Enum.sort()
  end

  defp ids(rows), do: rows |> Enum.map(& &1.id) |> Enum.sort()

  test "names a read of the documentation's pages and the fields it reads" do
    assert %{type: :read} = Ash.Resource.Info.action(Section, @source.read)
    assert {:locks, lock} = @source.reach
    assert Ash.Resource.Info.calculation(Section, lock).type == {:array, Ash.Type.String}

    for name <- [@source.title, :updated_at | @source.text],
        do: assert(Ash.Resource.Info.attribute(Section, name), "no attribute #{name}")

    assert {KnowledgeSources, :url, []} = @source.url
    assert @source.full_sweep_hours == 1
  end

  test "is what the plugin adds to the event, after what was there" do
    assert {:reply, %{maps: [%{key: "other"}, source]}} =
             KnowledgeSources.call(%{modules: [], maps: [%{key: "other"}]})

    assert source == @source
    assert {:reply, %{}} = KnowledgeSources.call(%{})
  end

  describe "a search finds" do
    setup do
      site = create_site!(active: true)
      other = create_site!(active: true)

      public = create_workspace!(site_id: site.id, skip_version: true, status: :active)
      stable = version!(site, public, :stable)

      private =
        create_workspace!(site_id: site.id, skip_version: true, status: :active)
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

      %{site: site, public: public, stable: stable, pages: pages}
    end

    test "a page whose review is not approved, or of a draft version, is never indexed",
         %{site: site, pages: pages} do
      assert indexed(site, pages.published).id == pages.published.id
      assert indexed(site, pages.unreviewed) == nil
      assert indexed(site, pages.draft_version) == nil
      assert indexed(site, pages.elsewhere) == nil
    end

    test "a page only for a reader it opens for", %{site: site, pages: pages} do
      candidates = Map.values(pages)
      member = create_user_with_permissions!(["members:read"], site_id: site.id)
      wide = create_user_with_permissions!(["members:*"], site_id: site.id)
      stranger = create_user_with_permissions!(["staff:read"], site_id: site.id)

      assert readable(site, nil, candidates) == ids([pages.published])
      assert readable(site, stranger, candidates) == ids([pages.published])

      for reader <- [member, wide] do
        assert readable(site, reader, candidates) ==
                 ids([pages.published, pages.locked, pages.private_doc])
      end
    end

    test "the lock a page opens with is its own, else its document's", %{site: site} = ctx do
      [own, inherited] =
        Ash.load!([ctx.pages.locked, ctx.pages.private_doc], :effective_permissions,
          tenant: site.id,
          authorize?: false
        )

      assert own.effective_permissions == ["members:read"]
      assert inherited.effective_permissions == ["members:read"]
    end

    test "a citation opens the page at its address, under its parent", ctx do
      %{site: site, public: public, stable: stable} = ctx
      parent = page!(site, stable, slug: "guides")
      child = page!(site, stable, slug: "install", parent_section_id: parent.id)

      assert KnowledgeSources.url(indexed(site, child), site.id) =~
               ~r"^(/en)?/docs/#{public.slug}/guides/install$"

      assert KnowledgeSources.url(indexed(site, parent), site.id) =~
               ~r"^(/en)?/docs/#{public.slug}/guides$"
    end
  end

  describe "the version a reader is shown" do
    setup do
      site = create_site!(active: true)
      document = create_workspace!(site_id: site.id, skip_version: true, status: :active)
      %{site: site, document: document}
    end

    test "only its pages are indexed, the newest published one by default", ctx do
      %{site: site, document: document} = ctx
      older = version!(site, document, :stable, published_at: ~U[2026-01-01 00:00:00Z])
      newer = version!(site, document, :stable, published_at: ~U[2026-05-01 00:00:00Z])
      _draft = version!(site, document, :draft, published_at: ~U[2026-09-01 00:00:00Z])
      old_page = page!(site, older, slug: "install")
      new_page = page!(site, newer, slug: "install")

      assert swept(site) == ids([new_page])
      assert indexed(site, old_page) == nil
    end

    test "the one marked latest wins over a newer one, and a draft marked latest never does",
         ctx do
      %{site: site, document: document} = ctx
      latest = version!(site, document, :stable, published_at: ~U[2026-01-01 00:00:00Z])
      newer = version!(site, document, :stable, published_at: ~U[2026-05-01 00:00:00Z])
      latest_page = page!(site, latest)
      _newer_page = page!(site, newer)

      latest
      |> Ash.Changeset.for_update(:mark_as_latest, %{}, tenant: site.id, authorize?: false)
      |> Ash.update!()

      assert swept(site) == ids([latest_page])

      other = create_workspace!(site_id: site.id, skip_version: true, status: :active)
      stable = version!(site, other, :stable)
      draft = version!(site, other, :draft, is_latest_for_version: true)
      stable_page = page!(site, stable)
      _draft_page = page!(site, draft)

      assert swept(site) == ids([latest_page, stable_page])
    end

    test "a page found as the reader is one of the shown version", ctx do
      %{site: site, document: document} = ctx
      older = version!(site, document, :stable, published_at: ~U[2026-01-01 00:00:00Z])
      newer = version!(site, document, :stable, published_at: ~U[2026-05-01 00:00:00Z])
      pages = [page!(site, older), page!(site, newer)]

      assert readable(site, nil, pages) == ids([List.last(pages)])
    end
  end
end
