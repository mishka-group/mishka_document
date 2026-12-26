# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.Helpers.Question do
  @moduledoc """
  What the box a table asks before it archives, restores or deletes a record calls that record.
  """

  @doc """
  The record's name, or the words of one that has none, on one line and cut after 60 characters.

      short("Our story")  #=> "Our story"
  """
  @spec short(String.t() | nil) :: String.t()
  def short(name) do
    name = name |> to_string() |> String.split() |> Enum.join(" ")
    if String.length(name) > 60, do: String.slice(name, 0, 59) <> "…", else: name
  end
end
