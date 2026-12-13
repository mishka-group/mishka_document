# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Resources.Helpers.Languages do
  @moduledoc """
  The languages a documentation list's Language filter and a documentation form's Language box
  offer, from the mishka_gervaz state they are read with (a table's or a form's).

  The languages come from the sites' settings (`MishkaCmsCore.Runtime.Languages.site/1`), never
  from the rows, so a site admin is never offered another site's languages. No query: the settings
  and the sites are read from their caches.
  """

  alias MishkaCmsCore.Runtime.Languages
  alias MishkaCmsCore.Runtime.Translations

  @doc """
  The `{label, code}` options for `state`: the site's languages in the site's order for a site admin
  and for a master who picked a site in the top bar (`current_user.site_id`); for a master on All
  sites, the site a form holds (`field_values.site_id`), else every site's languages
  (`MishkaCmsCore.Runtime.Translations.languages/1`).

      options(%{current_user: %{site_id: site_id}})
      #=> [{"FR", "fr"}, {"EN", "en"}]
  """
  @spec options(map()) :: [{String.t(), String.t()}]
  def options(%{current_user: %{site_id: site_id}}) when is_binary(site_id),
    do: labelled(Languages.site(site_id))

  def options(%{field_values: %{site_id: site_id}}) when is_binary(site_id),
    do: labelled(Languages.site(site_id))

  def options(_every_site), do: labelled(Translations.languages(nil))

  defp labelled(languages), do: Enum.map(languages, &{String.upcase(&1), &1})
end
