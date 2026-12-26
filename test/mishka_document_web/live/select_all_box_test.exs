# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Test.SelectAllBoxTest do
  @moduledoc """
  "Select all" over an empty list of documents is shut, as there is none to pick; it opens with the
  first one.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias MishkaDocument.Workspace
  alias MishkaDocumentWeb.Templates.DocumentCard
  alias MishkaGervaz.Table.Web.State

  defp shut?(total) do
    state = State.init("table", Workspace, %{id: "u-1", site_id: nil, permissions: []})

    box =
      (&DocumentCard.render/1)
      |> render_component(
        static: state.static,
        state: %{state | total_count: total, has_more?: false, loading: :loaded},
        stream: [],
        myself: nil,
        before_table: nil,
        empty?: total == 0,
        failed?: false
      )
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#document-card-select-all")

    assert Enum.count(box) == 1
    LazyHTML.attribute(box, "disabled") != []
  end

  test "is shut over no document, and open over one" do
    assert shut?(0)
    refute shut?(1)
  end
end
