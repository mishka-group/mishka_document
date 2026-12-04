# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.Changes.EventSite do
  @moduledoc """
  Writes an event's `site_id` column as it is recorded (`MishkaDocument.EventLog` `:create`): the
  site the action named in `ash_events_metadata`, else in its input, else in the attributes it set,
  else the changeset's tenant. Every action of the document resources names its site, so the log's
  reads and the CMS's Activity log filter a site's events by an indexed column, never inside JSONB.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    site_id =
      [:metadata, :data, :changed_attributes]
      |> Enum.find_value(&site_of(Ash.Changeset.get_attribute(changeset, &1)))
      |> Kernel.||(uuid(changeset.tenant))

    Ash.Changeset.force_change_attribute(changeset, :site_id, site_id)
  end

  defp site_of(%{site_id: site_id}) when not is_nil(site_id), do: uuid(site_id)
  defp site_of(%{"site_id" => site_id}), do: uuid(site_id)
  defp site_of(_none), do: nil

  defp uuid(value) when is_binary(value) do
    case Ecto.UUID.cast(value) do
      {:ok, id} -> id
      :error -> nil
    end
  end

  defp uuid(_value), do: nil
end
