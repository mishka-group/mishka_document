# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.HubTools do
  @moduledoc """
  The documentation's public reads an agent may call with no sign-in, on the `hub:tools` event
  of the CMS hub: the active documents and one document by its slug, and the published pages of
  them and one page by its id. Each is declared as plain data, so the documentation does not
  depend on the hub; when no hub is installed the event has no listener and nothing happens.

      %{
        name: "document:section:public_list",
        resource: MishkaDocument.Section,
        action: :public_list,
        open_to: :anyone,
        open_fields: [:title, :slug, :content],
        open_args: [:language]
      }

  A declaration opens nothing by itself. A master opens a site, a site admin puts the tool into
  an MCP open to anyone, and then the read runs with no actor, as a visitor's does: the action's
  own filter and `MishkaDocument.Resources.Preparations.OpenToActor` keep it to what a visitor of
  the site's pages may read, so a page of a version or a document that is not published, a
  locked (private) document or page and another site's row are never in the answer.

    * `open_fields` is an allow list: the answer holds only these and the record's id. A record's
      `permissions`, review states and `schema` are left out.
    * `open_args` are the action's own arguments a stranger may send; a list takes an optional
      `language` (a language tag such as `de`; every language when left out), a read of one
      record takes none, so a stranger sends its `slug` (a document) or its `id` (a page, whose
      slug is unique only under its parent). Both lists also take `limit` and `offset`.

  `tools/0` is what it declares; `MishkaDocument.Plugins.HubToolsTest` checks each one against
  its resource, the way the hub does before it offers a tool.
  """
  use MishkaInstaller.Event.Hook, event: "hub:tools", initial: %{priority: 50}

  alias MishkaDocument.{Section, Workspace}

  @workspace_fields [:name, :slug, :path, :description, :language]
  @section_fields [
    :title,
    :slug,
    :content,
    :order_position,
    :front_page,
    :change_version,
    :language,
    :workspace_version_id
  ]

  @impl true
  def call(%{tools: tools} = data) when is_list(tools),
    do: {:reply, %{data | tools: tools ++ tools()}}

  def call(data), do: {:reply, data}

  @doc "The documentation's reads open to anyone, as the hub's `hub:tools` event takes them."
  @spec tools() :: [map()]
  def tools do
    [
      tool("document:workspace:public_list", Workspace, :public_list, @workspace_fields, [],
        open_args: [:language],
        summary: "The site's documents"
      ),
      tool("document:workspace:public_get", Workspace, :public_get, @workspace_fields, [:slug],
        summary: "One document, by its slug"
      ),
      tool("document:section:public_list", Section, :public_list, @section_fields, [],
        open_args: [:language],
        summary: "The published pages of the site's documents, 20 at a time"
      ),
      tool("document:section:public_get", Section, :public_get, @section_fields, [:id],
        summary: "One published page of a document, by its id"
      )
    ]
  end

  defp tool(name, resource, action, fields, get_by, opts) do
    %{
      name: name,
      resource: resource,
      action: action,
      group: "content",
      default: :alone,
      open_to: :anyone,
      open_fields: fields,
      open_args: Keyword.get(opts, :open_args, []),
      get_by: get_by,
      summary: Keyword.fetch!(opts, :summary)
    }
  end
end
