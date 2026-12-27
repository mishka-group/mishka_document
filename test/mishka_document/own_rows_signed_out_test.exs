# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.OwnRowsSignedOutTest do
  @moduledoc """
  A removal of many rows by a caller who is not signed in is refused, not answered as done on no
  row: a reader's own bookmarks and follows.
  """
  use MishkaDocument.DataCase, async: false

  require Ash.Query

  @cases [
    {:create_section_bookmark!, :remove},
    {:create_workspace_follower!, :unfollow}
  ]

  for {factory, removal} <- @cases do
    test "#{factory} the row of a reader stays when nobody signed in removes it with others" do
      row = apply(MishkaDocument.Test.Factory, unquote(factory), [])

      assert %{status: :error, errors: [%Ash.Error.Forbidden{} | _]} =
               row.__struct__
               |> Ash.Query.filter(id == ^row.id)
               |> Ash.bulk_destroy(unquote(removal), %{}, actor: nil, return_errors?: true)

      assert {:ok, _row} = Ash.get(row.__struct__, row.id, authorize?: false)
    end
  end
end
