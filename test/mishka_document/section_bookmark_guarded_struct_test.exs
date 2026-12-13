# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.SectionBookmarkGuardedStructTest do
  @moduledoc """
  GuardedStruct.AshResource coverage for `MishkaDocument.SectionBookmark`: the page a bookmark is
  made for is a uuid; its owner is the actor, never input.
  """

  use ExUnit.Case, async: true
  @moduletag :unit

  alias MishkaDocument.SectionBookmark

  test "GS guards the page a bookmark takes" do
    assert MapSet.new([:section_id]) == SectionBookmark.__guarded_field_name_set__()
  end

  test "a uuid is taken and anything else refused" do
    id = Ecto.UUID.generate()

    assert {:ok, %{section_id: ^id}} = SectionBookmark.__guarded_change__(%{section_id: id})

    assert {:error, errors} = SectionBookmark.__guarded_change__(%{section_id: "nope"})
    assert Enum.any?(errors, &match?(%{field: :section_id}, &1))
  end
end
