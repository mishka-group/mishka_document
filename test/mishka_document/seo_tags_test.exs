# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.SeoTagsTest do
  @moduledoc """
  A stored head tag never runs a script: every create and update of a record that stores
  `seo_tags` refuses one with the sentence that names it, as the core refuses a page's
  (`MishkaCmsCore.Runtime.Resources.Validations.SeoTags`), and keeps the og: and twitter: tags a
  record shares itself with.
  """
  use MishkaDocument.DataCase, async: true

  alias MishkaDocument.{Note, NoteDraft, Section, SectionDraft, Workspace}

  @resources [Note, NoteDraft, Section, SectionDraft, Workspace]

  @refused [
    {%{tag: "script", attrs: %{"src" => "https://evil.test/a.js"}, content: "alert(1)"},
     "<script>"},
    {%{tag: "meta", attrs: %{"name" => "author", "onclick" => "alert(1)"}, content: "Ada"},
     ~s|<meta onclick="alert(1)">|},
    {%{tag: "meta", attrs: %{"http-equiv" => "refresh"}, content: "0;url=https://evil.test"},
     ~s|<meta http-equiv="refresh">|},
    {%{tag: "link", attrs: %{"rel" => "canonical", "href" => "javascript:alert(1)"}},
     ~s|<link href="javascript:alert(1)">|}
  ]

  @shared [
    %{tag: "meta", attrs: %{"property" => "og:title"}, content: "Shared"},
    %{tag: "meta", attrs: %{"name" => "twitter:card"}, content: "summary_large_image"},
    %{tag: "link", attrs: %{"rel" => "canonical", "href" => "https://example.test/a"}}
  ]

  setup do
    site = create_site!()
    master = create_user!()
    %{site: site, master: master}
  end

  defp writes do
    for resource <- @resources,
        action <- Ash.Resource.Info.actions(resource),
        action.type in [:create, :update],
        :seo_tags in action.accept,
        do: {resource, action}
  end

  test "every create and update that takes seo_tags refuses a tag that could run a script", ctx do
    assert writes() |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort() ==
             Enum.sort(@resources)

    for {resource, action} <- writes(), {tag, markup} <- @refused do
      message = ctx |> changeset(resource, action, [tag]) |> refusal()

      assert message =~ markup <> " cannot be a head tag",
             "#{inspect(resource)}.#{action.name}: #{inspect(message)}"
    end
  end

  test "every create and update that takes seo_tags keeps the og: and twitter: tags", ctx do
    for {resource, action} <- writes() do
      assert ctx |> changeset(resource, action, @shared) |> refusal() == nil,
             "#{inspect(resource)}.#{action.name}"
    end
  end

  test "a workspace that holds a refused tag is not written, and its tags stay as they were", %{
    site: site
  } do
    workspace = create_workspace!(site_id: site.id, seo_tags: @shared)
    [{script, _markup} | _rest] = @refused

    assert {:error, %Ash.Error.Invalid{} = error} =
             workspace
             |> Ash.Changeset.for_update(:update, %{seo_tags: [script]}, tenant: site.id)
             |> Ash.update(authorize?: false)

    assert Exception.message(error) =~ "<script> cannot be a head tag"

    assert length(Ash.reload!(workspace, tenant: site.id, authorize?: false).seo_tags) ==
             length(@shared)
  end

  defp changeset(ctx, resource, %{type: :create} = action, tags),
    do:
      Ash.Changeset.for_create(resource, action.name, %{seo_tags: tags},
        actor: ctx.master,
        tenant: ctx.site.id
      )

  defp changeset(ctx, resource, %{type: :update} = action, tags) do
    resource
    |> struct(id: Ash.UUID.generate(), site_id: ctx.site.id, seo_tags: [])
    |> Ash.Changeset.for_update(action.name, %{seo_tags: tags},
      actor: ctx.master,
      tenant: ctx.site.id
    )
  end

  defp refusal(changeset) do
    Enum.find_value(changeset.errors, fn
      %{field: :seo_tags, message: message} when is_binary(message) -> message
      _other -> nil
    end)
  end
end
