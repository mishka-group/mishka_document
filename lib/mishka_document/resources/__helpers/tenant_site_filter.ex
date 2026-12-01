# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.Helpers.TenantSiteFilter do
  @moduledoc """
  Ash preparation that filters event logs by the actor's site_id.

  An event keeps its site in its `site_id` column (`MishkaDocument.Resources.Changes.EventSite`),
  and this preparation keeps a site user's reads to it.

  - Master users (site_id: nil) see all events — no filter applied.
  - Tenant users see only events of their site,
    AND only events created by system (no actor) or by tenant users (not master users).
  - Anything else, a missing actor included, sees no event.
  """
  use Ash.Resource.Preparation
  require Ash.Query

  @impl true
  def prepare(query, _opts, context) do
    case context.actor do
      %{site_id: site_id} when is_binary(site_id) ->
        Ash.Query.filter(
          query,
          site_id == ^site_id and (is_nil(actor_id) or not is_nil(actor.site_id))
        )

      %{id: _, site_id: nil} ->
        query

      _ ->
        Ash.Query.filter(query, false)
    end
  end
end
