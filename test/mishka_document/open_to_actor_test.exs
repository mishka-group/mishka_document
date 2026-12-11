# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.OpenToActorTest do
  @moduledoc """
  The statement a public read is kept to its reader by gives the answer `AccessPermissions` gives
  (`MishkaDocument.Resources.Preparations.OpenToActor`), and a read of records that name no lock
  asks nothing more than the records.

  The first half is a differential test: random sets of names a reader holds, random locks on
  documents, their versions, their clone records and their pages, and for each reader the records a
  list returns, the pages and count of a page at a time, and the records asked for one by one are
  compared with what `AccessPermissions.match?/3` says of every record's lock.

  Then pages: trees of them, as deep as a draw makes them and with a loop, an archived parent and a
  parent in another version among them, are compared with `EffectivePermissions` and the checker.
  The last part counts the statements a read costs, with and without a lock anywhere.
  """
  use MishkaDocument.DataCase, async: false

  import ExUnitProperties
  import StreamData

  require Ash.Query

  alias MishkaCmsCore.Accounts.Checks.AccessPermissions
  alias MishkaDocument.{Section, Workspace, WorkspaceVersion, WorkspaceVersionLineage}

  @moduletag :unit
  @moduletag :property

  # Segments the random names are made of: the surfaces the checker treats apart, and a few areas.
  @segments ~w(admin dashboard api blog post document section x y)

  # How a forest is damaged, one forest of each in a draw.
  @damages [:foreign_parent, :loop, :archived_parent]

  describe "the statement answers as AccessPermissions does" do
    property "for documents, versions, clone records and pages, by list and a page at a time" do
      check all(
              locks <- locks_gen(36),
              held <- readers_gen(15),
              max_runs: 2
            ) do
        site = create_site!()

        records =
          for {lock, index} <- Enum.with_index(locks, 1) do
            document = document!(site, "doc-#{index}", lock)
            version = version!(site, document)
            page = page!(site, version, "page-#{index}", [])

            clone =
              if rem(index, 3) == 0, do: clone!(site, document, version), else: nil

            %{lock: lock, document: document, version: version, page: page, clone: clone}
          end

        for names <- held do
          actor = reader(site, names)
          shown = Enum.filter(records, &visible?(actor, &1.lock))

          expected = %{
            documents: shown |> Enum.map(& &1.document.id) |> Enum.sort(),
            versions:
              shown
              |> Enum.flat_map(&[&1.version.id | List.wrap(&1.clone && &1.clone.new_version_id)])
              |> Enum.sort(),
            pages: shown |> Enum.map(& &1.page.id) |> Enum.sort(),
            clones: shown |> Enum.flat_map(&List.wrap(&1.clone && &1.clone.id)) |> Enum.sort()
          }

          drawn = inspect(%{held: names, locks: locks})

          assert ids(read_documents(site, actor)) == expected.documents,
                 "documents for #{drawn}"

          assert ids(read_versions(site, actor)) == expected.versions, "versions for #{drawn}"
          assert ids(read_pages(site, actor)) == expected.pages, "pages for #{drawn}"
          assert ids(read_clones(site, actor)) == expected.clones, "clones for #{drawn}"

          page =
            Workspace
            |> Ash.Query.for_read(:public_list, %{}, actor: actor, tenant: site.id)
            |> Ash.Query.sort(:slug)
            |> Ash.read!(actor: actor, tenant: site.id, page: [limit: 5, count: true])

          assert page.count == length(expected.documents), "count for #{drawn}"
          assert length(page.results) == min(5, length(expected.documents)), "page for #{drawn}"
        end
      end
    end

    # The readers and the locks must reach every outcome the statement has to tell apart, or the
    # comparison would pass on a statement that answered the same to all of them.
    test "the drawn readers and locks reach every outcome the statement tells apart" do
      actor_of = fn names -> reader(%{id: Ecto.UUID.generate()}, names) end

      outcomes =
        tuple({locks_gen(36), readers_gen(15)})
        |> Enum.take(20)
        |> Enum.reduce(%{}, fn {locks, held}, outcomes ->
          for names <- held, lock <- locks, reduce: outcomes do
            outcomes -> Map.update(outcomes, outcome(actor_of.(names), lock), 1, &(&1 + 1))
          end
        end)

      assert Enum.all?(
               [:unlocked, :held, :not_held, :covered_but_not_counted],
               &(Map.get(outcomes, &1, 0) > 5)
             ),
             inspect(outcomes)
    end

    property "for a document asked for alone" do
      check all(
              locks <- locks_gen(12),
              held <- readers_gen(4),
              max_runs: 4
            ) do
        site = create_site!()

        documents =
          for {lock, index} <- Enum.with_index(locks, 1),
              do: {lock, document!(site, "doc-#{index}", lock)}

        visitor_and_readers = [nil | Enum.map(held, &reader(site, &1))]

        for actor <- visitor_and_readers, {lock, document} <- documents do
          drawn = inspect(%{held: actor && Enum.map(actor.permissions, & &1.name), lock: lock})

          result =
            Ash.get(Workspace, document.id,
              action: :public_get,
              actor: actor,
              tenant: site.id
            )

          if visible?(actor, lock) do
            assert {:ok, _document} = result, drawn
          else
            assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} = result,
                   drawn
          end
        end
      end
    end
  end

  describe "a name that holds punctuation" do
    test "matches only the names the checker matches" do
      site = create_site!()

      locks = [
        "docs:v1.2",
        "docs:v1x2",
        "docs:v1.*",
        "docs:v1",
        "docs:(x)",
        "docs:x+",
        "docs:naïve"
      ]

      documents =
        for {lock, n} <- Enum.with_index(locks) do
          {lock, document!(site, "punct-#{n}", [lock])}
        end

      for held <- [
            "docs:v1.2",
            "docs:v1.*",
            "docs:v1*",
            "docs:*",
            "docs:(x)",
            "docs:x+",
            "docs:naïve",
            "*"
          ] do
        actor = %{id: Ecto.UUID.generate(), site_id: site.id, permissions: [%{name: held}]}

        expected =
          documents
          |> Enum.filter(fn {lock, _document} -> visible?(actor, [lock]) end)
          |> Enum.map(fn {_lock, document} -> document.id end)
          |> Enum.sort()

        assert ids(read_documents(site, actor)) == expected, "held #{held}"
      end
    end
  end

  describe "a page whose own lock differs from its document's" do
    property "opens for whoever the checker opens it for, and is left out of every list otherwise" do
      check all(
              locks <-
                fixed_map(%{
                  document: lock_gen(),
                  top: lock_gen(),
                  middle: lock_gen(),
                  leaf: lock_gen()
                }),
              held <- readers_gen(6),
              max_runs: 10
            ) do
        site = create_site!()
        document = document!(site, "mixed", locks.document)
        version = version!(site, document)
        top = page!(site, version, "top", locks.top)
        middle = page!(site, version, "middle", locks.middle, parent_section_id: top.id)
        leaf = page!(site, version, "leaf", locks.leaf, parent_section_id: middle.id)
        bare = page!(site, version, "bare", [], parent_section_id: leaf.id)

        page_locks = %{
          top.id => top.permissions,
          middle.id => middle.permissions,
          leaf.id => leaf.permissions,
          bare.id => []
        }

        for names <- held do
          actor = reader(site, names)

          expected =
            [top, middle, leaf, bare]
            |> Enum.filter(fn page ->
              visible?(
                actor,
                effective(page, [top, middle, leaf, bare], document.permissions, page_locks)
              )
            end)
            |> Enum.map(& &1.id)
            |> Enum.sort()

          seen =
            Section
            |> Ash.Query.for_read(
              :public_list_at_workspace_version,
              %{workspace_version_id: version.id},
              actor: actor,
              tenant: site.id
            )
            |> Ash.read!(actor: actor, tenant: site.id, page: false)
            |> ids()

          assert seen == expected, inspect(%{held: names, locks: locks})
        end
      end
    end
  end

  # A COUNT IS OF WHAT THE LIST HOLDS. `Ash.count/2` runs none of a read's `before_action` hooks, so
  # a list kept to its reader only there counted the records the reader may not open: the library
  # told a guest how many locked documents there are.
  describe "a count of a list prepared for its site" do
    setup do
      site = create_site!()
      open = document!(site, "open", [])
      locked = document!(site, "locked", ["members:read"])
      open_version = version!(site, open)
      locked_version = version!(site, locked)
      page!(site, open_version, "seen", [])
      page!(site, open_version, "kept", ["members:read"])
      page!(site, locked_version, "behind", [])

      %{site: site, reader: user!(site, ["members:read"])}
    end

    test "counts what the reader may open, as the list lists it", ctx do
      for {actor, documents, versions, pages} <- [{nil, 1, 1, 1}, {ctx.reader, 2, 2, 3}] do
        as = [actor: actor, tenant: ctx.site.id]

        assert count(Workspace, :public_list, as) == documents
        assert count(WorkspaceVersion, :public_list, as) == versions
        assert count(Section, :public_list, as) == pages

        assert length(Ash.read!(Ash.Query.for_read(Workspace, :public_list, %{}, as), as)) ==
                 documents
      end
    end
  end

  defp count(resource, action, as),
    do: resource |> Ash.Query.for_read(action, %{}, as) |> Ash.count!(as)

  describe "while nothing is locked" do
    setup do
      site = create_site!()
      plain = document!(site, "plain", [])
      version = version!(site, plain)
      top = page!(site, version, "top", [])
      leaf = page!(site, version, "leaf", [], parent_section_id: top.id)

      %{
        site: site,
        plain: plain,
        version: version,
        top: top,
        leaf: leaf,
        lineage: clone!(site, plain, version),
        reader: user!(site, ["members:read"])
      }
    end

    test "a list of documents, versions or clone records is its own statement", ctx do
      for actor <- [nil, ctx.reader] do
        {documents, statements} = with_queries(fn -> read_documents(ctx.site, actor) end)
        assert ids(documents) == [ctx.plain.id]
        assert length(statements) == 1

        {versions, statements} = with_queries(fn -> read_versions(ctx.site, actor) end)
        assert length(versions) == 2
        assert length(statements) == 1

        {clones, statements} = with_queries(fn -> read_clones(ctx.site, actor) end)
        assert ids(clones) == [ctx.lineage.id]
        assert length(statements) == 1
      end
    end

    test "a page of documents is the page and its count, and nothing more", ctx do
      for actor <- [nil, ctx.reader] do
        {page, statements} =
          with_queries(fn ->
            Workspace
            |> Ash.Query.for_read(:public_list, %{}, actor: actor, tenant: ctx.site.id)
            |> Ash.read!(actor: actor, tenant: ctx.site.id, page: [limit: 10, count: true])
          end)

        assert page.count == 1
        assert length(statements) == 2
      end
    end

    test "a list of pages is its own statement", ctx do
      for actor <- [nil, ctx.reader] do
        {pages, statements} = with_queries(fn -> read_pages(ctx.site, actor) end)

        assert length(pages) == 2
        assert length(statements) == 1
      end
    end
  end

  describe "while a page of the site is locked" do
    test "a list of pages is its own statement still" do
      site = create_site!()
      locked = document!(site, "locked", [])
      version = version!(site, locked)
      secret = page!(site, version, "secret", ["members:read"])
      page!(site, version, "under", [], parent_section_id: secret.id)
      plain = document!(site, "plain", [])
      other = version!(site, plain)
      page!(site, other, "open", [])
      reader = user!(site, ["members:read"])

      for {actor, expected} <- [
            {nil, ["open"]},
            {user!(site, ["others:read"]), ["open"]},
            {reader, ["open", "secret", "under"]}
          ] do
        {pages, statements} = with_queries(fn -> read_pages(site, actor) end)

        assert Enum.sort(Enum.map(pages, & &1.slug)) == expected
        assert length(statements) == 1
      end
    end
  end

  describe "a page filed where a tree is not meant to have it" do
    test "meets the lock of the pages it is really under, and no other" do
      site = create_site!()
      guest = nil
      members = user!(site, ["members:read"])

      document = document!(site, "plain", [])
      version = version!(site, document)
      other = version!(site, document!(site, "elsewhere", []))

      across = page!(site, other, "across", ["members:read"])
      stray = page!(site, version, "stray", [])
      parent!(stray, across)

      locked = page!(site, version, "locked", ["members:read"])
      archived = page!(site, version, "archived", [], parent_section_id: locked.id)
      below = page!(site, version, "below", [], parent_section_id: archived.id)
      archive!(archived)

      loop_a = page!(site, version, "loop-a", ["members:read"])
      loop_b = page!(site, version, "loop-b", [], parent_section_id: loop_a.id)
      parent!(loop_a, loop_b)

      seen = fn actor ->
        Section
        |> Ash.Query.for_read(
          :public_list_at_workspace_version,
          %{workspace_version_id: version.id},
          actor: actor,
          tenant: site.id
        )
        |> Ash.read!(actor: actor, tenant: site.id, page: false)
        |> Enum.map(& &1.slug)
        |> Enum.sort()
      end

      assert seen.(guest) == ["below", "stray"]
      assert seen.(members) == ["below", "locked", "loop-a", "loop-b", "stray"]

      locks =
        Section
        |> Ash.Query.filter(id in ^[stray.id, below.id, loop_b.id])
        |> Ash.Query.load(:effective_permissions)
        |> Ash.read!(tenant: site.id, authorize?: false)
        |> Map.new(&{&1.slug, &1.effective_permissions})

      assert locks == %{"stray" => [], "below" => [], "loop-b" => ["members:read"]}
    end
  end

  describe "a tree of pages" do
    property "opens for whoever EffectivePermissions and the checker open it for, however deep, " <>
               "looped, archived or filed under another version's page" do
      check all(
              forests <- fixed_list(for damage <- @damages, do: forest_gen(damage)),
              held <- readers_gen(12),
              max_runs: 4
            ) do
        site = create_site!()

        built =
          for {forest, round} <- Enum.with_index(forests, 1) do
            document = document!(site, "forest-#{round}", forest.document_lock)
            version = version!(site, document)
            other = version!(site, document!(site, "other-#{round}", forest.other_lock))
            nodes = grow(site, version, round, forest.nodes)
            foreign = page!(site, other, "foreign-#{round}", forest.foreign_lock)

            damage(nodes, foreign, forest)
            %{document: document, version: version}
          end

        for names <- held do
          actor = reader(site, names)

          for %{version: version, document: document} <- built do
            expected =
              Section
              |> Ash.Query.filter(workspace_version_id == ^version.id)
              |> Ash.Query.load(:effective_permissions)
              |> Ash.read!(tenant: site.id, authorize?: false)
              |> Enum.filter(&visible?(actor, &1.effective_permissions))
              |> ids()

            seen =
              Section
              |> Ash.Query.for_read(
                :public_list_at_workspace_version,
                %{workspace_version_id: version.id},
                actor: actor,
                tenant: site.id
              )
              |> Ash.read!(actor: actor, tenant: site.id, page: false)
              |> ids()

            assert seen == expected,
                   "#{document.slug} (#{inspect(document.permissions)}) for " <>
                     inspect(%{held: names, forests: forests})
          end
        end
      end
    end
  end

  # ---------------------------------------------------------------------------

  # What a page opens with: its own, else its nearest parent's, else its document's.
  defp effective(page, pages, document_lock, locks) do
    by_id = Map.new(pages, &{&1.id, &1})

    case locks[page.id] do
      [_ | _] = own ->
        own

      _none ->
        case by_id[page.parent_section_id] do
          nil -> document_lock
          parent -> effective(parent, pages, document_lock, locks)
        end
    end
  end

  defp outcome(_actor, []), do: :unlocked

  defp outcome(actor, lock) do
    held = Enum.map(actor.permissions, & &1.name)

    api_covered? =
      Enum.any?(lock, fn entry ->
        String.starts_with?(entry, "admin:api:") and
          Enum.any?(held, &AccessPermissions.covers?(&1, entry))
      end)

    cond do
      AccessPermissions.match?(actor, %{}, permissions: lock) -> :held
      api_covered? -> :covered_but_not_counted
      true -> :not_held
    end
  end

  defp visible?(nil, lock), do: lock == []

  defp visible?(actor, lock),
    do: lock == [] or AccessPermissions.match?(actor, %{}, permissions: lock)

  # A forest of up to twenty-two pages, as deep as the draw makes it, a quarter of them naming a lock.
  defp grow(site, version, round, nodes) do
    nodes
    |> Stream.with_index()
    |> Enum.reduce(%{}, fn {%{parent: parent, lock: own}, index}, made ->
      overrides = parent_override(made, parent)
      Map.put(made, index, page!(site, version, "r#{round}-#{index + 1}", own, overrides))
    end)
    |> Enum.sort()
    |> Enum.map(&elem(&1, 1))
  end

  defp parent_override(_made, nil), do: []
  defp parent_override(made, index), do: [parent_section_id: Map.fetch!(made, index).id]

  # What a tree is not meant to hold and the reads must still agree on: a page filed under another
  # version's, two pages under each other, and a page whose parent was archived.
  defp damage(nodes, foreign, %{damage: damage, hit: hit}) do
    [a, b, c, d] = Enum.map(hit, &Enum.at(nodes, &1))

    case damage do
      :foreign_parent ->
        parent!(a, foreign)

      :loop ->
        parent!(a, b)
        parent!(b, a)

      :archived_parent ->
        archive!(c)
        parent!(d, c)
    end
  end

  defp parent!(section, parent) do
    {1, _} =
      MishkaDocument.Repo.update_all(
        from(s in "mishka_document_sections",
          where: s.id == type(^section.id, :binary_id),
          update: [set: [parent_section_id: type(^parent.id, :binary_id)]]
        ),
        []
      )

    :ok
  end

  defp archive!(section) do
    {1, _} =
      MishkaDocument.Repo.update_all(
        from(s in "mishka_document_sections",
          where: s.id == type(^section.id, :binary_id),
          update: [set: [archived_at: ^DateTime.utc_now()]]
        ),
        []
      )

    :ok
  end

  # A reader holding the permissions `names`. A map rather than a user: the checker reads only the
  # names.
  defp reader(site, names) do
    %{
      id: Ecto.UUID.generate(),
      site_id: site.id,
      permissions: Enum.map(names, &%{name: &1})
    }
  end

  defp user!(site, permissions), do: create_user_with_permissions!(permissions, site_id: site.id)

  defp document!(site, slug, permissions) do
    create_workspace!(
      site_id: site.id,
      skip_version: true,
      status: :active,
      slug: slug,
      language: "en",
      permissions: permissions
    )
  end

  defp version!(site, document, overrides \\ []) do
    create_workspace_version!(
      [
        site_id: site.id,
        workspace_id: document.id,
        status: :stable,
        version_number: "1.0.0",
        is_latest_for_version: true,
        published_at: ~U[2026-03-01 00:00:00Z]
      ] ++ overrides
    )
  end

  defp clone!(site, document, source) do
    version = version!(site, document, version_number: "2.0.0", is_latest_for_version: false)

    create_workspace_version_lineage!(
      site_id: site.id,
      new_version_id: version.id,
      source_version_id: source.id
    )
  end

  defp page!(site, version, slug, permissions, overrides \\ []) do
    create_section!(
      [
        site_id: site.id,
        workspace_version_id: version.id,
        slug: slug,
        language: "en",
        content_review_status: :approved,
        technical_review_status: :approved,
        permissions: permissions
      ] ++ overrides
    )
  end

  defp read_documents(site, actor) do
    Workspace
    |> Ash.Query.for_read(:public_list, %{}, actor: actor, tenant: site.id)
    |> Ash.read!(actor: actor, tenant: site.id, page: false)
  end

  defp read_versions(site, actor) do
    WorkspaceVersion
    |> Ash.Query.for_read(:public_list, %{}, actor: actor, tenant: site.id)
    |> Ash.read!(actor: actor, tenant: site.id, page: false)
  end

  defp read_clones(site, actor) do
    WorkspaceVersionLineage
    |> Ash.Query.for_read(:public_recent_clones, %{}, actor: actor, tenant: site.id)
    |> Ash.read!(actor: actor, tenant: site.id, page: [limit: 200])
    |> Map.fetch!(:results)
  end

  defp read_pages(site, actor) do
    Section
    |> Ash.Query.for_read(:public_list, %{}, actor: actor, tenant: site.id)
    |> Ash.read!(actor: actor, tenant: site.id, page: false)
  end

  defp ids(records), do: records |> Enum.map(& &1.id) |> Enum.sort()

  # A list whose length is drawn in `range` whatever the generation size, so the smallest and the
  # largest lists are reached from the first run.
  defp list_between(data, min..max//_) do
    bind(integer(min..max), &fixed_list(List.duplicate(data, &1)))
  end

  # Two draws in five name nothing, the others name one to three permissions.
  defp lock_gen do
    frequency([{2, constant([])}, {3, list_between(name_gen(), 1..3)}])
    |> map(&Enum.uniq/1)
  end

  defp locks_gen(count), do: fixed_list(List.duplicate(lock_gen(), count))

  # A name made of one to three segments, now and then under `admin:api` or `admin:dashboard`.
  defp name_gen do
    gen all(
          prefix <-
            frequency([
              {1, constant(["admin", "api"])},
              {1, constant(["admin", "dashboard"])},
              {3, constant([])}
            ]),
          rest <- list_between(member_of(@segments), 1..3)
        ) do
      Enum.join(prefix ++ rest, ":")
    end
  end

  # A name a reader holds: a name like a lock's, sometimes with a segment made a wildcard, and
  # sometimes the wildcard alone.
  defp held_name_gen do
    frequency([
      {1, constant("*")},
      {1, bind(name_gen(), &wildcard_somewhere/1)},
      {1, map(name_gen(), &wildcard_last/1)},
      {3, name_gen()}
    ])
  end

  defp wildcard_somewhere(name) do
    segments = String.split(name, ":")

    map(integer(0..(length(segments) - 1)), fn index ->
      segments |> List.replace_at(index, "*") |> Enum.join(":")
    end)
  end

  defp wildcard_last(name) do
    name |> String.split(":") |> Enum.drop(-1) |> Kernel.++(["*"]) |> Enum.join(":")
  end

  # The names `count` readers hold: the first holds nothing, the others one to four names.
  defp readers_gen(count) do
    held = map(list_between(held_name_gen(), 1..4), &Enum.uniq/1)
    map(fixed_list(List.duplicate(held, count - 1)), &[[] | &1])
  end

  # A forest of twenty-two pages, each filed under an earlier one or nowhere, a quarter of them
  # naming a lock, and the four pages the damage is done to.
  defp forest_gen(damage) do
    fixed_map(%{
      document_lock: lock_gen(),
      other_lock: lock_gen(),
      foreign_lock: lock_gen(),
      nodes: fixed_list(for n <- 1..22, do: node_gen(n)),
      hit: map(shuffle(Enum.to_list(0..21)), &Enum.take(&1, 4)),
      damage: constant(damage)
    })
  end

  defp node_gen(n) do
    parent =
      case n do
        1 -> constant(nil)
        _later -> frequency([{1, constant(nil)}, {4, integer(0..(n - 2))}])
      end

    fixed_map(%{
      parent: parent,
      lock: frequency([{1, lock_gen()}, {3, constant([])}])
    })
  end
end
