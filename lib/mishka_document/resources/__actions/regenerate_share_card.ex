# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.Actions.RegenerateShareCard do
  @moduledoc """
  Draws a record's share card again, over the old picture: the Regenerate button of the record's
  Share image field, as an action a person or an agent runs.

  The generic action takes the record's id. The record is read as the caller, through `:master_get`
  and with no tenant when `:master` is set, so the resource's own policies decide who may. The card
  it shows is `MishkaDocument.ShareCards.target/1`, queued with `force: true`
  (`MishkaCmsCore.Runtime.ShareCard.refresh/3`) and drawn in the background; the answer says it was
  queued. A record a reader cannot open (a document not active, a page not approved by both
  reviews or in a version not published, a version's front page, a group heading with no page of
  its own) shows no card and is refused with a sentence saying so. Nothing is saved.

  ## Usage

      action :regenerate_share_card, :map do
        argument :section_id, :uuid, allow_nil?: false

        run {MishkaDocument.Resources.Actions.RegenerateShareCard, record: :section_id}
      end

  ## Options

  * `:record` - Required. The argument that holds the record's id.
  * `:master` - Read the record through `:master_get` on every site. Defaults to `false`.
  """
  use Ash.Resource.Actions.Implementation
  use Gettext, backend: MishkaCmsCore.Gettext

  alias Ash.Error.Action.InvalidArgument
  alias Ash.Error.Query.NotFound
  alias MishkaCmsCore.Runtime.ShareCard
  alias MishkaDocument.ShareCards

  @impl true
  def run(input, opts, context) do
    record_id = Map.fetch!(input.arguments, Keyword.fetch!(opts, :record))

    with {:ok, record} when not is_nil(record) <-
           Ash.get(input.resource, record_id, record_opts(context, opts[:master] == true)),
         {:record, _kind, _captures} = target <- ShareCards.target(record),
         :ok <- ShareCard.refresh(record.site_id, target, force: true) do
      {:ok, %{queued: true, card: target_name(target)}}
    else
      {:ok, nil} -> {:error, NotFound.exception(resource: input.resource)}
      nil -> {:error, no_card(Keyword.fetch!(opts, :record))}
      {:error, error} -> {:error, error}
    end
  end

  defp record_opts(context, true),
    do: Ash.Scope.to_opts(context, action: :master_get, tenant: nil)

  defp record_opts(context, false), do: Ash.Scope.to_opts(context)

  defp target_name({:record, kind, _captures}), do: kind

  defp no_card(field) do
    InvalidArgument.exception(
      field: field,
      message:
        dgettext(
          "errors",
          "This record shows no share card: only an active document and a page that both reviews approve, in a published version, have one."
        )
    )
  end
end
