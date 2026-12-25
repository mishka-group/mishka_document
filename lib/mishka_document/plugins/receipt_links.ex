# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.ReceiptLinks do
  @moduledoc """
  "Open the record" of an agent receipt about a page or a note, on Mishka Automation's
  `automation:receipt:links` event: the Sections page of the version it belongs to, with the page
  or the note open in its form (`MishkaDocumentWeb.Live.Admin.Dashboard.Section.Index`). The
  documentation does not depend on Automation; when it is not installed the event is never asked
  and nothing happens.

  A receipt names the record alone, so its version is read here, one query; the link holds no more
  than that version's id. Automation decides who sees it: a person who may open that page and read
  the record. A record that is gone has no link, and any other keeps the one Automation gives it,
  its list.
  """
  use MishkaInstaller.Event.Hook, event: "automation:receipt:links", initial: %{priority: 50}

  use Gettext, backend: MishkaCmsCore.Gettext

  alias MishkaDocument.{Note, Section}

  @impl true
  def call(
        %{resource: "MishkaDocument.Section", subject_id: id, link: nil, site_id: site_id} = data
      )
      when is_binary(id) and is_binary(site_id) do
    case read(Section, id, site_id, []) do
      {:ok, %{workspace_version_id: version}} ->
        {:reply, %{data | link: link(gettext("Open the page"), version, %{"section" => id})}}

      _none ->
        {:reply, data}
    end
  end

  def call(%{resource: "MishkaDocument.Note", subject_id: id, link: nil, site_id: site_id} = data)
      when is_binary(id) and is_binary(site_id) do
    case read(Note, id, site_id, [:section]) do
      {:ok, %{section: %{workspace_version_id: version}}} ->
        {:reply, %{data | link: link(gettext("Open the note"), version, %{"note" => id})}}

      _none ->
        {:reply, data}
    end
  end

  def call(data), do: {:reply, data}

  defp read(resource, id, site_id, load) do
    Ash.get(resource, id,
      tenant: site_id,
      authorize?: false,
      load: load,
      not_found_error?: false
    )
  end

  defp link(label, version, query) do
    path = "/admin/dashboard/document/sections/#{version}?" <> URI.encode_query(query)
    %{label: label, path: path}
  end
end
