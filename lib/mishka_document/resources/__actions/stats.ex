# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.Actions.Stats do
  @moduledoc """
  The documentation's figures, read as the actor: the ones across the top of the Documents
  dashboard (`MishkaDocumentWeb.Live.Admin.Dashboard.Home.StatsLive`), and what an agent reads
  through `document:workspace:stats`.

  ## Usage

      action :stats, :map do
        validate {MishkaCmsCore.Runtime.Resources.Validations.TenantContext, require_master: false}
        run MishkaDocument.Resources.Actions.Stats
      end

      MishkaDocument.Workspace
      |> Ash.ActionInput.for_action(:stats, %{}, actor: admin, tenant: admin.site_id)
      |> Ash.run_action()
      #=> {:ok,
      #     %{
      #       documents: %{total: 12, added: 2, updated_at: ~U[2026-12-13 09:12:00Z]},
      #       pages: %{total: 140, approved: 97, updated_at: ~U[2026-12-13 10:40:00Z]},
      #       contributors: %{total: 6, active: 1}
      #     }}

  On the tenant action (`:stats`) every figure is of the tenant's site, and on its master twin
  (`:master_stats`, no tenant) of every site:

    * `documents` — the documents (`MishkaDocument.Workspace`), how many were added in the last
      seven days, and when one was last changed;
    * `pages` — the pages (`MishkaDocument.Section`), how many both their reviews approve, and when
      one was last changed;
    * `contributors` — the accounts the event log (`MishkaDocument.EventLog`) has writing a
      document, a version, a page, a note or a draft of either, and how many did in the last day.

  Each figure is read through its resource's own read (`:read` on a tenant, `:master_read` with
  none) and policies, so it is `nil` when those refuse the actor: `pages` needs the section area,
  `contributors` an area the events are about. A master asking for one site reads that site's
  events only. Three reads in all, one per resource, each asking the database for every figure it
  gives at once.
  """
  use Ash.Resource.Actions.Implementation

  require Ash.Query

  import Ash.Expr, only: [expr: 1]

  alias MishkaDocument.{
    EventLog,
    Note,
    NoteDraft,
    Section,
    SectionDraft,
    Workspace,
    WorkspaceVersion
  }

  @written [Workspace, WorkspaceVersion, Section, Note, SectionDraft, NoteDraft]

  @impl true
  def run(_input, _opts, context) do
    opts = Ash.Scope.to_opts(context)
    week_ago = DateTime.add(DateTime.utc_now(), -7, :day)
    day_ago = DateTime.add(DateTime.utc_now(), -1, :day)

    with {:ok, documents} <-
           Workspace
           |> read(opts)
           |> figures(opts, [
             {:total, :count},
             {:added, :count, query: [filter: expr(inserted_at >= ^week_ago)]},
             {:updated_at, :max, field: :updated_at}
           ]),
         {:ok, pages} <-
           Section
           |> read(opts)
           |> figures(opts, [
             {:total, :count},
             {:approved, :count,
              query: [
                filter:
                  expr(
                    content_review_status == :approved and technical_review_status == :approved
                  )
              ]},
             {:updated_at, :max, field: :updated_at}
           ]),
         {:ok, contributors} <-
           EventLog
           |> read(opts)
           |> Ash.Query.filter(
             resource in ^@written and action_type in [:create, :update] and not is_nil(actor_id)
           )
           |> of_site(opts[:tenant])
           |> figures(opts, [
             {:total, :count, field: :actor_id, uniq?: true},
             {:active, :count,
              field: :actor_id, uniq?: true, query: [filter: expr(occurred_at >= ^day_ago)]}
           ]) do
      {:ok, %{documents: documents, pages: pages, contributors: contributors}}
    end
  end

  defp read(resource, opts),
    do: Ash.Query.for_read(resource, read_action(opts[:tenant]), %{}, opts)

  defp read_action(nil), do: :master_read
  defp read_action(_tenant), do: :read

  defp of_site(query, nil), do: query
  defp of_site(query, site_id), do: Ash.Query.filter(query, site_id == ^site_id)

  defp figures(query, opts, aggregates),
    do: query |> Ash.aggregate(aggregates, opts) |> readable()

  defp readable({:ok, figures}), do: {:ok, figures}
  defp readable({:error, %Ash.Error.Forbidden{}}), do: {:ok, nil}
  defp readable({:error, error}), do: {:error, error}
end
