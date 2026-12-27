# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Live.Admin.Dashboard.WorkspaceVersion.Index do
  @moduledoc false
  use MishkaCmsCore.ExtensionLiveView

  on_mount MishkaCmsCore.Accounts.AdminSite

  # Tells an agent receipt this page received the broadcast of the row it is about.
  on_mount MishkaCmsCore.Agent.UiObserver

  alias MishkaCmsCore.Accounts.User
  alias MishkaCmsCoreWeb.Live.Admin.Windows
  alias MishkaDocument.WorkspaceVersion
  alias MishkaDocumentWeb.Live.Admin.Dashboard.FormWindow
  alias MishkaGervaz.Resource.Info.Form, as: Info
  alias MishkaGervaz.Table.Web.UrlSync

  @form_window "workspace-version-form-modal"

  # A delete takes the versions cloned from the deleted one with it, and a clone made or made
  # independent changes what deleting its source would take: the table reads every row again after
  # each, so each row's delete confirmation names what it would take.
  @rereads [:destroy, :master_destroy, :detach, :master_detach]

  @impl true
  def mount(%{"id" => workspace_id}, _session, socket) do
    current_user = socket.assigns.current_user
    workspace = MishkaDocument.Workspace.for_viewer(current_user, workspace_id)

    socket =
      socket
      |> assign(:page_title, gettext("Workspace Versions"))
      |> FormWindow.attach()
      |> assign(:workspace_id, workspace_id)
      |> assign(:workspace, workspace)
      |> assign(:url_state, nil)
      |> assign(:form_window, @form_window)
      |> assign(:form_defaults, form_defaults(workspace_id, workspace))
      |> subscribe_when_connected(current_user)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, uri, socket) do
    url_state = UrlSync.decode(params, uri, MishkaDocument.WorkspaceVersion)
    {:noreply, assign(socket, :url_state, url_state)}
  end

  defp subscribe_when_connected(socket, user) do
    if connected?(socket), do: subscribe_to_pubsub(socket, user), else: socket
  end

  defp subscribe_to_pubsub(socket, %User{site_id: nil}) do
    Phoenix.PubSub.subscribe(MishkaCmsCore.PubSub, "workspace_version:created")
    Phoenix.PubSub.subscribe(MishkaCmsCore.PubSub, "workspace_version:updated")
    Phoenix.PubSub.subscribe(MishkaCmsCore.PubSub, "workspace_version:destroyed")
    socket
  end

  defp subscribe_to_pubsub(socket, %User{site_id: site_id}) when is_binary(site_id) do
    Phoenix.PubSub.subscribe(
      MishkaCmsCore.PubSub,
      "workspace_version:#{site_id}:created"
    )

    Phoenix.PubSub.subscribe(
      MishkaCmsCore.PubSub,
      "workspace_version:#{site_id}:updated"
    )

    Phoenix.PubSub.subscribe(
      MishkaCmsCore.PubSub,
      "workspace_version:#{site_id}:destroyed"
    )

    socket
  end

  defp subscribe_to_pubsub(socket, _), do: socket

  @impl true
  def handle_info({:form_saved, :create, result}, socket) do
    {:noreply,
     socket
     |> Windows.close(@form_window)
     |> put_flash(:success, created_message(result))}
  end

  @impl true
  def handle_info({:form_saved, :update, _result}, socket) do
    {:noreply,
     socket
     |> Windows.close(@form_window)
     |> put_flash(:success, gettext("Workspace version updated successfully"))}
  end

  @impl true
  def handle_info({:form_cancelled, _resource}, socket) do
    {:noreply, Windows.close(socket, @form_window)}
  end

  # A row's Clone is the form of a new version with "Clone from" chosen.
  @impl true
  def handle_info({:row_action, "clone", %{"id" => id}}, socket) do
    user = socket.assigns.current_user

    with true <- WorkspaceVersion.clone_allowed?(user),
         {:ok, %WorkspaceVersion{workspace_id: workspace_id} = source}
         when workspace_id == socket.assigns.workspace_id <- load_version(user, id) do
      {:noreply, open_form(socket, %{source_version_id: source.id, status: :draft})}
    else
      _refused_or_missing ->
        {:noreply, put_flash(socket, :error, gettext("This version cannot be copied."))}
    end
  end

  @impl true
  def handle_info({:row_action, _event, _payload}, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:show_modal, _id}, socket), do: {:noreply, socket}

  @impl true
  def handle_info(
        %Phoenix.Socket.Broadcast{
          topic: "workspace_version" <> _,
          payload: %Ash.Notifier.Notification{data: data} = notification
        },
        socket
      ) do
    if Map.get(data, :workspace_id) == socket.assigns.workspace_id do
      send_update(
        MishkaGervaz.Table.Web.Live,
        [id: "workspace-versions-table"] ++ refresh(notification)
      )
    end

    {:noreply, socket}
  end

  @impl true
  def handle_info({:put_flash, kind, message}, socket) do
    {:noreply, put_flash(socket, kind, message)}
  end

  @impl true
  def handle_info(_msg, socket), do: {:noreply, socket}

  @impl true
  def handle_event("add_version", _params, socket), do: {:noreply, open_form(socket)}
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp form_defaults(workspace_id, workspace),
    do: %{workspace_id: workspace_id, site_id: workspace && workspace.site_id}

  defp open_form(%{assigns: %{workspace_id: id, workspace: workspace}} = socket, chosen \\ %{}) do
    defaults = id |> form_defaults(workspace) |> Map.merge(chosen)

    send_update(MishkaGervaz.Form.Web.Live,
      id: Info.component_id(WorkspaceVersion),
      record_id: nil,
      reset: true,
      defaults: defaults
    )

    socket |> assign(:form_defaults, defaults) |> Windows.open(@form_window)
  end

  # What a created version says: what it copied, when it was copied from another.
  defp created_message(%WorkspaceVersion{__metadata__: %{cloned: cloned}} = version) do
    gettext("Version {$version} created from {$source} — {$pages}, {$notes} copied",
      version: version.version_number,
      source: cloned.from,
      pages:
        gettext(".input {$count :number}\n.match $count\none {{1 page}}\n* {{{$count} pages}}",
          count: cloned.pages
        ),
      notes:
        gettext(".input {$count :number}\n.match $count\none {{1 note}}\n* {{{$count} notes}}",
          count: cloned.notes
        )
    )
  end

  defp created_message(_version), do: gettext("Workspace version created successfully")

  defp refresh(%Ash.Notifier.Notification{action: %{name: name}}) when name in @rereads,
    do: [gervaz_refresh: true]

  defp refresh(%Ash.Notifier.Notification{
         action: %{type: :create},
         data: %{source_version_id: id}
       })
       when is_binary(id),
       do: [gervaz_refresh: true]

  defp refresh(notification), do: [pubsub_notification: notification]

  defp load_version(%User{site_id: nil} = user, id),
    do: Ash.get(WorkspaceVersion, id, action: :master_get, actor: user)

  defp load_version(%User{site_id: site_id} = user, id) when is_binary(site_id),
    do: Ash.get(WorkspaceVersion, id, action: :read, actor: user, tenant: site_id)

  defp load_version(_user, _id), do: :error
end
