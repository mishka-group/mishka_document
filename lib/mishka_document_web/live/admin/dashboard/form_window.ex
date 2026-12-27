# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Live.Admin.Dashboard.FormWindow do
  @moduledoc """
  The window a dashboard list page keeps its add and edit form in. It stays open until Cancel, its
  close button or Escape, and each of them asks "Discard your changes?" before what was typed or
  chosen in it is lost. A form's own Cancel asks when its resource names
  `MishkaDocumentWeb.Live.Admin.Dashboard.CancelAsks` for the form's `events`.

  The window is gervaz's, and what counts as a change and the question are the core's
  (`MishkaCmsCoreWeb.Live.Admin.Windows`). This module is the one drawing of it the document's pages
  share, and adds the ways off the page: a link, the browser's Back and Forward, and a closed tab.
  Those are held by `PbLeaveGuard`, the guard of the admin's own bundle (`mishka_cms_builder`), as no
  `Phoenix.LiveView.JS` command hears them.

      def mount(_params, _session, socket), do: {:ok, FormWindow.attach(socket)}

      <button phx-click={Windows.show("tag-window", MishkaDocument.Tag)}>Add Tag</button>

      <FormWindow.window id="tag-window" resource={MishkaDocument.Tag} current_user={@current_user} />

      <FormWindow.question question={@question} changed?={Windows.dirty?(assigns)} />

  A row's button shows it with `shown/1`, and the page with `Windows.open/2`. A page hides it with
  `Windows.close/2` once its form is saved or cancelled. A hidden form keeps what was typed, so what
  opens it starts it over: `Windows.show/2` does, a gervaz Edit does, and a page sends it
  `reset: true`.
  """
  use Phoenix.Component
  use Gettext, backend: MishkaCmsCore.Gettext

  import Phoenix.LiveView,
    only: [
      attach_hook: 4,
      navigation_type: 2,
      push_event: 3,
      push_navigate: 2,
      push_patch: 2,
      redirect: 2,
      send_update: 2
    ]

  alias MishkaCmsCoreWeb.Live.Admin.{Ask, Windows}
  alias MishkaCmsCoreWeb.UIAdapters.Admin
  alias MishkaGervaz.Resource.Info.Form, as: FormInfo
  alias MishkaGervaz.UIAdapters.Tailwind

  @leave :document_leave_page

  @doc "Puts the windows' hooks on the page, and the answer to a link or a Back that was held."
  @spec attach(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def attach(socket) do
    socket
    |> Windows.attach()
    |> attach_hook(:document_form_window, :handle_event, &leaving/3)
    |> attach_hook(:document_form_window, :handle_info, &decided/2)
  end

  @doc """
  The `Phoenix.LiveView.JS` a row's button runs to show the window `id`: the row's own event fills
  the form.
  """
  @spec shown(String.t()) :: struct()
  def shown(id), do: id |> Windows.opened() |> Tailwind.show_window(id)

  attr :id, :string, required: true
  attr :resource, :atom, required: true
  attr :current_user, :any, required: true
  attr :defaults, :any, default: nil, doc: "the values a new record starts with"

  @doc "The window `id` with the add and edit form of `resource` in it."
  @spec window(map()) :: Phoenix.LiveView.Rendered.t()
  def window(assigns) do
    ~H"""
    <.frame id={@id}>
      <.live_component
        module={MishkaGervaz.Form.Web.Live}
        id={FormInfo.component_id(@resource)}
        resource={@resource}
        current_user={@current_user}
        defaults={@defaults}
        notify_dirty
      />
    </.frame>
    """
  end

  attr :id, :string, required: true
  attr :class, :string, default: "sm:w-[min(768px,calc(100vw-48px))]"
  attr :body_class, :string, default: "px-6 py-5"
  slot :inner_block, required: true

  @doc """
  The window alone, for a page that draws more in it than one form. A form in it is mounted with
  `notify_dirty`.
  """
  @spec frame(map()) :: Phoenix.LiveView.Rendered.t()
  def frame(assigns) do
    ~H"""
    <Admin.window
      id={@id}
      request_close={Windows.ask_close(@id)}
      class={@class}
      body_class={@body_class}
    >
      {render_slot(@inner_block)}
    </Admin.window>
    """
  end

  attr :question, :any, required: true, doc: "the page's `@question`"
  attr :changed?, :boolean, required: true, doc: "whether the open form holds changes"

  @doc "The question over the windows, and what holds a link while a form holds changes. Drawn last."
  @spec question(map()) :: Phoenix.LiveView.Rendered.t()
  def question(assigns) do
    ~H"""
    <span
      id="document-leave-guard"
      phx-hook="PbLeaveGuard"
      data-armed={to_string(@changed? and is_nil(@question))}
      data-asking={to_string(not is_nil(@question))}
      data-forms="true"
      hidden
    ></span>
    <Ask.window question={@question} />
    """
  end

  # The address comes from the browser, so only a path of this site is opened. It is decided one
  # message later, after the form has said that a change made right before the press holds.
  defp leaving("leaving", %{"to" => "/" <> rest = to} = params, socket) do
    unless String.starts_with?(rest, "/") or String.contains?(rest, "\\"),
      do: send(self(), {@leave, to, params})

    {:halt, socket}
  end

  defp leaving("leaving", _nowhere, socket), do: {:halt, socket}
  defp leaving(_event, _params, socket), do: {:cont, socket}

  defp decided({@leave, to, params}, socket) do
    case Windows.dirty?(socket.assigns) do
      true ->
        body = gettext("What you typed in this window is lost.")
        {:halt, Ask.discard(socket, body, &(&1 |> put_away() |> go(to, params)))}

      false ->
        {:halt, go(socket, to, params)}
    end
  end

  # Discard does what the form's Cancel does: the form starts over, and the page closes its window.
  defp decided({:document_cancel_form, id, resource}, socket) do
    body = gettext("What you typed in this window is lost.")

    {:halt,
     Ask.discard(socket, body, fn socket ->
       send_update(MishkaGervaz.Form.Web.Live, id: id, record_id: nil, reset: true)
       send(self(), {:form_cancelled, resource})
       socket
     end)}
  end

  defp decided(_message, socket), do: {:cont, socket}

  defp put_away(%{assigns: %{open_windows: open}} = socket),
    do: Enum.reduce(open, socket, &Windows.close(&2, &1))

  defp go(socket, _to, %{"step" => true}), do: push_event(socket, "pb:leave-step", %{})

  # A page of another `live_session` is a page load.
  defp go(socket, to, params) do
    case {navigation_type(socket, to), params} do
      {:href, _params} -> redirect(socket, to: to)
      {:patch, %{"patch" => true}} -> push_patch(socket, to: to)
      _live -> push_navigate(socket, to: to)
    end
  end
end
