# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Test.LanguageTagTest do
  @moduledoc """
  The language of a document, a page, a page draft and a tag is stored as its canonical tag, the
  core's one rule for every language field
  (`MishkaCmsCore.Runtime.Resources.Changes.CanonicalLanguage`): what is typed in any case is stored
  as CLDR writes it, and what is not a language is refused on the field.
  """
  use MishkaDocument.DataCase, async: false

  import MishkaDocument.Test.Factory

  alias MishkaDocument.{Section, SectionDraft, Tag, Workspace}

  @kinds [
    {Workspace, :create_workspace!},
    {Section, :create_section!},
    {SectionDraft, :create_section_draft!},
    {Tag, :create_document_tag!}
  ]

  for {resource, factory} <- @kinds do
    @resource resource
    @factory factory

    describe "#{inspect(resource)}" do
      test "a site admin's create stores the canonical tag of what was typed" do
        site = create_site!()

        record =
          apply(MishkaDocument.Test.Factory, @factory, [[site_id: site.id, language: "PT-br"]])

        assert record.language == "pt-BR"
      end

      test "a master's create stores it too" do
        site = create_site!()

        record =
          @resource
          |> Ash.Changeset.for_create(:master_create, master_params(@resource, site),
            authorize?: false
          )
          |> Ash.create!()

        assert record.language == "zh-Hant"
      end

      test "an update by a site admin or a master stores the canonical tag" do
        site = create_site!()
        record = apply(MishkaDocument.Test.Factory, @factory, [[site_id: site.id]])

        assert update!(record, :update, "ZH-HANT", tenant: site.id).language == "zh-Hant"
        assert update!(record, :master_update, "iw", []).language == "he"
        assert update!(record, :update, "fr_FR", tenant: site.id).language == "fr-FR"
      end

      test "what is not a language is refused on the field, for a site admin and a master" do
        site = create_site!()
        record = apply(MishkaDocument.Test.Factory, @factory, [[site_id: site.id]])

        for {action, opts} <- [update: [tenant: site.id], master_update: []],
            language <- ["xx", "English", "e", "123"] do
          assert {:error, %Ash.Error.Invalid{errors: errors}} =
                   record
                   |> Ash.Changeset.for_update(
                     action,
                     %{language: language},
                     [authorize?: false] ++ opts
                   )
                   |> Ash.update()

          assert Enum.any?(errors, &(&1.field == :language))
        end
      end
    end
  end

  defp update!(record, action, language, opts) do
    record
    |> Ash.Changeset.for_update(action, %{language: language}, [authorize?: false] ++ opts)
    |> Ash.update!()
  end

  defp master_params(resource, site) do
    n = System.unique_integer([:positive])
    common = %{site_id: site.id, language: "zh-hant", slug: "a-#{n}"}
    Map.merge(common, own_params(resource, site))
  end

  defp own_params(Workspace, _site), do: %{name: "A document", status: :active}
  defp own_params(Tag, _site), do: %{name: "A tag"}

  defp own_params(Section, site),
    do: %{title: "A page", content: "Words.", workspace_version_id: version!(site).id}

  defp own_params(SectionDraft, site),
    do: %{
      title: "A draft",
      content: "Words.",
      change_version: "0.0.1",
      version_increment_type: :minor,
      workspace_version_id: version!(site).id
    }

  defp version!(site) do
    create_workspace_version!(
      workspace_id: create_workspace!(site_id: site.id, skip_version: true).id,
      site_id: site.id,
      status: :draft
    )
  end
end
