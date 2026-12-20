# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.KnowledgeSources do
  @moduledoc """
  The documentation's published pages as a linked source of Mishka Automation's Knowledge, on the
  `knowledge:sources` event: a site admin picks "Mishka Document" as the way a memory keeps its
  pages, and a search of that memory finds the pages where they are, with no copy kept as a note.
  The source is declared as plain data, so the documentation does not depend on Automation; when
  it is not installed the event has no listener and nothing happens.

  What a reader finds is what a visitor of the site's pages reads, by the documentation's own
  rules:

    * the pages are indexed through `:public_list_shown` read by the system: only the pages of the
      version each document shows a reader (the one marked latest among the published ones, else
      the newest published), so a page of a draft version or of an older one is never indexed, a
      page is found once, and a page whose content or technical review is not approved is left out
      too; a page that leaves that read, as when another version becomes the shown one, leaves
      search at the next read of every page, which runs every hour (`full_sweep_hours: 1`), as a
      version's write touches no page;
    * each candidate is read again through `:public_list_shown` as the reader before it is
      answered, so `MishkaDocument.Resources.Preparations.OpenToActor` keeps out a page of a
      version or a document that is not published, a locked page or document, a page its site's
      page keeps closed, and another site's page;
    * `reach: {:locks, :effective_permissions}` tags a page with the lock it opens with (its own,
      else the nearest page above it, else its document's), so a reader who may not open it is
      filtered out before ranking.

  A citation opens the page at its address on the site (`url/2`).
  """
  use MishkaInstaller.Event.Hook, event: "knowledge:sources", initial: %{priority: 50}

  require Ash.Query

  alias MishkaCmsCore.Runtime.Languages
  alias MishkaDocument.{Address, Provision, Section}

  @tree [:id, :slug, :parent_section_id, :front_page, :group_heading, :group_page]

  @impl true
  def call(%{maps: maps} = data) when is_list(maps),
    do: {:reply, %{data | maps: maps ++ [source()]}}

  def call(data), do: {:reply, data}

  @doc "The linked source the documentation declares."
  @spec source() :: map()
  def source do
    %{
      key: "document.pages",
      label: "Mishka Document",
      summary: "The published pages of the documentation, searched where they are.",
      mode: :linked,
      resource: Section,
      read: :public_list_shown,
      title: :title,
      text: [:content],
      format: :html,
      url: {__MODULE__, :url, []},
      reach: {:locks, :effective_permissions},
      full_sweep_hours: 1
    }
  end

  @doc """
  The address of `section` on `site_id`, as the documentation's sitemap writes it: under its
  document's own address when it has one, else under the documentation's base by the document's
  slug, its parents' slugs first; its document's address for a front page; `nil` for a group with
  no page of its own. Two queries: its document, and its version's page tree.
  """
  @spec url(struct(), String.t()) :: String.t() | nil
  def url(section, site_id) do
    %{workspace_version: %{workspace: workspace}} =
      Ash.load!(section, [workspace_version: :workspace], tenant: site_id, authorize?: false)

    section
    |> segments(site_id)
    |> address(workspace, site_id)
  end

  defp segments(section, site_id) do
    Section
    |> Ash.Query.for_read(:public_list, %{}, tenant: site_id, authorize?: false)
    |> Ash.Query.filter(workspace_version_id == ^section.workspace_version_id)
    |> Ash.Query.select(@tree)
    |> Ash.read!(page: false)
    |> Address.paths()
    |> Map.get(section.id)
  end

  defp address(nil, _workspace, _site_id), do: nil

  defp address([], %{path: own} = workspace, site_id) when is_binary(own) and own != "",
    do: Languages.url(own, front(workspace), site_id)

  defp address([], workspace, site_id),
    do: Languages.url(Provision.item_paths().workspace, front(workspace), site_id)

  defp address(segments, %{path: own} = workspace, site_id) when is_binary(own) and own != "",
    do: Languages.url(Address.page_paths(own).page, page(workspace, segments), site_id)

  defp address(segments, workspace, site_id),
    do: Languages.url(Provision.item_paths().section, page(workspace, segments), site_id)

  defp front(workspace),
    do: %{Languages.capture() => workspace.language, "workspace" => workspace.slug}

  defp page(workspace, segments),
    do: Map.put(front(workspace), "section", Enum.join(segments, "/"))
end
