# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.SectionTagGuardedStructTest do
  @moduledoc """
  GuardedStruct.AshResource coverage for `MishkaDocument.SectionTag`: the page and the tag a link
  is made between are uuids.
  """

  use ExUnit.Case, async: true
  @moduletag :unit

  alias MishkaDocument.SectionTag

  test "GS guards the two ids a link takes" do
    assert MapSet.new([:section_id, :tag_id]) == SectionTag.__guarded_field_name_set__()
  end

  test "a uuid is taken and anything else refused" do
    id = Ecto.UUID.generate()

    assert {:ok, %{section_id: ^id, tag_id: ^id}} =
             SectionTag.__guarded_change__(%{section_id: id, tag_id: id})

    assert {:error, errors} =
             SectionTag.__guarded_change__(%{section_id: "not-a-uuid", tag_id: id})

    assert Enum.any?(errors, &match?(%{field: :section_id}, &1))
  end
end
