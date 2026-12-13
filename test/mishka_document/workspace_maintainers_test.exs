# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.WorkspaceMaintainersTest do
  @moduledoc """
  Tests how the maintainers of a workspace are ordered for the reader.
  """
  use ExUnit.Case, async: true

  alias MishkaDocument.Resources.Calculations.WorkspaceMaintainers

  defp people(names),
    do: for({name, id} <- Enum.with_index(names), do: %{"user_id" => "id-#{id}", "name" => name})

  defp names(listed, locale),
    do:
      Localize.with_locale(locale, fn ->
        listed |> WorkspaceMaintainers.order() |> Enum.map(& &1["name"])
      end)

  describe "order/1" do
    test "puts accented names where the reader's alphabet puts them, not at the end by bytes" do
      listed = people(["Zoë", "Ölçer", "Ana", "Émile"])

      assert names(listed, :en) == ["Ana", "Émile", "Ölçer", "Zoë"]
      refute names(listed, :en) == Enum.sort(Enum.map(listed, & &1["name"]))
    end

    test "follows the language of the reader, Swedish puts ö after z" do
      listed = people(["Östen", "Zoë", "Ana"])

      assert names(listed, :en) == ["Ana", "Östen", "Zoë"]
      assert names(listed, :sv) == ["Ana", "Zoë", "Östen"]
    end

    test "orders names that read the same by user id" do
      listed = [
        %{"user_id" => "b", "name" => "Ana"},
        %{"user_id" => "a", "name" => "ana"}
      ]

      assert Enum.map(
               Localize.with_locale(:en, fn -> WorkspaceMaintainers.order(listed) end),
               & &1["user_id"]
             ) ==
               ["a", "b"]
    end
  end
end
