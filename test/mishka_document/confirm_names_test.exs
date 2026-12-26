# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.ConfirmNamesTest do
  @moduledoc """
  The box a table of the documents asks before it archives, restores or deletes says which record it is,
  by what its row shows, or how many rows are picked; and its button says the same thing as the
  question. The tables are found, not listed: a new one with a question fails here until it names
  its record.
  """
  use ExUnit.Case, async: true

  import MishkaCmsCore.Test.Text
  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias MishkaDocument.{Issue, NoteDraft, Section, SectionDraft, Tag, Workspace, WorkspaceVersion}
  alias MishkaGervaz.Helpers
  alias MishkaGervaz.Question
  alias MishkaGervaz.Resource.Info.Table
  alias MishkaGervaz.Table.Web.State

  # Each table, with what its box calls a record and the field its row shows it by.
  @tables [
    {Issue, "issue", :title},
    {NoteDraft, "note draft", :title},
    {Section, "section", :title},
    {SectionDraft, "section draft", :title},
    {Tag, "tag", :name},
    {Workspace, "workspace", :name},
    {WorkspaceVersion, "version", :version_number}
  ]

  defp tables do
    {:ok, modules} = :application.get_key(:mishka_document, :modules)

    for module <- modules,
        Spark.Dsl.is?(module, Ash.Resource),
        MishkaGervaz.Resource in Spark.extensions(module),
        do: module
  end

  defp asks?(%{confirm: confirm}), do: confirm not in [nil, false]
  defp asks?(_separator), do: false

  # What each row of `resource` that asks calls its button, and what it asks about a record its row
  # shows as `name`.
  defp asked(resource, field, name) do
    record = struct(resource, %{field => name})

    for %{confirm: confirm, name: action_name} = action <- row_actions(resource),
        asks?(action),
        action_name != :detach,
        do: {label(action), confirm |> Helpers.resolve_confirm(record) |> unmarked()}
  end

  # A button with no words of its own reads the word of its type.
  defp label(%{ui: %{label: label}}) when not is_nil(label), do: Helpers.resolve_label(label)
  defp label(%{type: :destroy}), do: "Delete"
  defp label(%{type: :unarchive}), do: "Restore"
  defp label(%{type: :permanent_destroy}), do: "Delete permanently"

  # The buttons of a row, those of its menu too.
  defp row_actions(resource) do
    case Table.config(resource).row_actions do
      %{actions: actions, dropdowns: menus} -> actions ++ Enum.flat_map(menus, & &1.items)
      nil -> []
    end
  end

  # A version has no archive.
  defp boxes("version", name),
    do: [{"Delete", "Permanently delete the version #{name}? This cannot be undone."}]

  defp boxes(kind, name) do
    [
      {"Archive", "Archive the #{kind} #{name}?"},
      {"Delete permanently", "Permanently delete the #{kind} #{name}? This cannot be undone."},
      {"Restore", "Restore the #{kind} #{name}?"}
    ]
  end

  # What each bulk box of `resource` asks about `count` rows, `nil` when the table cannot tell.
  defp asked_of_many(resource, count) do
    for %{confirm: confirm} = action <- Table.bulk_actions(resource), asks?(action) do
      confirm |> Question.build(count, count: count) |> Map.fetch!(:title) |> unmarked()
    end
  end

  test "every table of the documents that asks is among those read here" do
    asking =
      for table <- tables(),
          Enum.any?(row_actions(table) ++ Table.bulk_actions(table), &asks?/1),
          do: table

    assert Enum.sort(asking) == @tables |> Enum.map(&elem(&1, 0)) |> Enum.sort()
  end

  test "a row's box names the record as its row does, quotes and markup as they were typed" do
    for {resource, kind, field} <- @tables,
        name <- [~s(Our story), ~s(The "best" <b>50%</b> {$name} %{name} {{off}})] do
      assert Enum.sort(asked(resource, field, name)) == boxes(kind, "“#{name}”"),
             inspect(resource)
    end
  end

  test "a long name is cut, and one of many lines stands on one" do
    long = String.duplicate("a", 200)

    for {resource, _kind, field} <- @tables do
      for {_label, box} <- asked(resource, field, long),
          do: assert(box =~ "“#{String.duplicate("a", 59)}…”")

      for {_label, box} <- asked(resource, field, "One\n  two"),
          do: assert(box =~ "“One two”")
    end
  end

  test "a bulk box says how many are picked, and asks for all when the table cannot tell" do
    for {resource, kind, _field} <- @tables do
      many = asked_of_many(resource, 12)
      assert length(many) == length(boxes(kind, "")), inspect(resource)
      for box <- many, do: assert(box =~ " 12 selected ", inspect({resource, box}))
      for box <- asked_of_many(resource, 1), do: assert(box =~ " the selected ", box)

      for box <- asked_of_many(resource, nil),
          do: assert(box =~ ~r/^[A-Z][a-z ]+ selected [a-z ]+\?/, box)
    end
  end

  # What each template a table can be drawn with draws while a bulk question of it is asked.
  defp drawn_asking(resource, confirm) do
    state = State.init("table", resource, %{id: "u-1", site_id: nil, permissions: []})

    for template <- Enum.uniq([state.template | state.static.switchable_templates]) do
      html =
        render_component(&template.render/1,
          static: state.static,
          state: state,
          stream: [],
          myself: nil,
          before_table: nil,
          empty?: true,
          failed?: false,
          question: Question.build(confirm, 2, count: 2)
        )

      {template, html}
    end
  end

  test "a bulk box opens in every template that can draw its table" do
    for {resource, _kind, _field} <- @tables,
        %{confirm: confirm} = action <- Table.bulk_actions(resource),
        asks?(action),
        {template, html} <- drawn_asking(resource, confirm) do
      assert html =~ ~s(data-role="gervaz-question"), inspect({resource, template, action.name})
    end
  end
end
