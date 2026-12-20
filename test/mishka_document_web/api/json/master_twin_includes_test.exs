# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Api.Json.MasterTwinIncludesTest do
  @moduledoc """
  A master reaches a record's neighbours through the `master_*` twin of each plain relationship,
  because the twin reads without a site. Each twin is listed in `json_api includes` next to the plain
  one, so a master's include loads it; the twin's own filter answers only a caller with no site, so
  the same include on a tenant route loads nothing or is refused.
  """

  use MishkaDocument.ConnCase

  import MishkaDocument.Test.Factory

  @moduletag :unit
  @moduletag :capture_log

  @password "Password123!"
  @sign_in "/api/json/v1/auth/user/sign-in"

  setup do
    MishkaCmsCore.Runtime.States.SiteState.clear()
    Application.put_env(:ash_json_api, MishkaDocument, router: MishkaDocument.TestRouter)

    site =
      create_site!(name: "localhost", host: "localhost", active: true, priority: 50, master: true)

    MishkaCmsCore.Runtime.States.SiteState.save(%{
      id: site.id,
      name: site.name,
      host: site.host,
      priority: site.priority,
      active: site.active,
      master: site.master
    })

    permission = named_permission!("admin:api:*")

    master =
      MishkaCmsCore.Accounts.User
      |> Ash.Changeset.for_create(:create, %{
        email: "master@example.com",
        hashed_password: Bcrypt.hash_pwd_salt(@password)
      })
      |> Ash.create!(authorize?: false, tenant: nil)
      |> Ash.Changeset.for_update(:assign_permissions, %{permission_ids: [permission.id]},
        authorize?: false
      )
      |> Ash.update!()

    tenant_admin =
      create_user!(
        email: "admin@example.com",
        password: @password,
        password_confirmation: @password,
        site_id: site.id
      )
      |> Ash.Changeset.for_update(:assign_permissions, %{permission_ids: [permission.id]},
        authorize?: false,
        tenant: site.id
      )
      |> Ash.update!()

    on_exit(fn ->
      MishkaCmsCore.Runtime.States.SiteState.delete(site.id)
      MishkaCmsCore.Runtime.States.SiteState.clear()
    end)

    workspace = create_workspace!(site_id: site.id, skip_version: true)

    older =
      create_workspace_version!(
        workspace_id: workspace.id,
        site_id: site.id,
        version_number: "1.0.0"
      )

    newer =
      create_workspace_version!(
        workspace_id: workspace.id,
        site_id: site.id,
        version_number: "1.1.0",
        source_version_id: older.id
      )

    parent = create_section!(site_id: site.id, workspace_version_id: newer.id, slug: "parent")

    child =
      create_section!(
        site_id: site.id,
        workspace_version_id: newer.id,
        slug: "child",
        parent_section_id: parent.id
      )

    note = create_note!(site_id: site.id, section_id: child.id)

    section_draft =
      create_section_draft!(
        site_id: site.id,
        workspace_version_id: newer.id,
        source_section_id: parent.id,
        parent_section_id: parent.id
      )

    note_draft =
      create_note_draft!(
        site_id: site.id,
        section_id: child.id,
        workspace_version_id: newer.id,
        source_note_id: note.id
      )

    %{
      master: master,
      tenant_admin: tenant_admin,
      cases: [
        {"note", note, "master_section", child.id},
        {"section", child, "master_parent_section", parent.id},
        {"section-draft", section_draft, "master_workspace_version", newer.id},
        {"section-draft", section_draft, "master_source_section", parent.id},
        {"section-draft", section_draft, "master_parent_section", parent.id},
        {"note-draft", note_draft, "master_workspace_version", newer.id},
        {"note-draft", note_draft, "master_section", child.id},
        {"note-draft", note_draft, "master_source_note", note.id},
        {"workspace-version", newer, "master_workspace", workspace.id},
        {"workspace-version", newer, "master_source_version", older.id}
      ]
    }
  end

  defp token(user, headers) do
    body = %{
      "type" => "user",
      "attributes" => %{"email" => to_string(user.email), "password" => @password}
    }

    response = make_api_request(@sign_in, body, headers: headers)

    assert response.status == 201
    %{"meta" => %{"token" => token}} = JSON.decode!(response.resp_body)
    token
  end

  defp include(scope, resource, record, twin, token, headers) do
    path =
      "/api/json/v1/#{scope}/admin/mishka-document/#{resource}/#{record.id}?include=#{twin}"

    make_api_request(path, %{},
      method: :get,
      headers: [{"authorization", "Bearer #{token}"} | headers]
    )
  end

  defp included_ids(response),
    do: response.resp_body |> JSON.decode!() |> Map.get("included", []) |> Enum.map(& &1["id"])

  test "a master includes every master_ twin", %{master: master, cases: cases} do
    headers = [{"x-no-tenant", "true"}]
    token = token(master, headers)

    for {resource, record, twin, expected_id} <- cases do
      response = include("master", resource, record, twin, token, headers)

      assert response.status == 200, "#{resource} include=#{twin} answered #{response.status}"

      assert expected_id in included_ids(response),
             "#{resource} include=#{twin} did not load #{expected_id}"
    end
  end

  test "a site admin loads nothing through a master_ twin", %{tenant_admin: admin, cases: cases} do
    token = token(admin, [])

    for {resource, record, twin, expected_id} <- cases do
      response = include("tenant", resource, record, twin, token, [])

      assert response.status in [200, 400],
             "#{resource} include=#{twin} answered #{response.status}"

      refute expected_id in included_ids(response),
             "a site admin loaded #{expected_id} through #{resource} include=#{twin}"
    end
  end
end
