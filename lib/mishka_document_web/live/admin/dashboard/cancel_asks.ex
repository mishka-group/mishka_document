# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Live.Admin.Dashboard.CancelAsks do
  @moduledoc """
  The events of a gervaz form whose Cancel asks "Discard your changes?" while the form holds
  changes, as the close button and Escape of its window do. A resource names it for its form:

      mishka_gervaz do
        form do
          events MishkaDocumentWeb.Live.Admin.Dashboard.CancelAsks
        end
      end

  The page asks, not the form, so one question at a time is open:
  `MishkaDocumentWeb.Live.Admin.Dashboard.FormWindow` answers it, on a form mounted with
  `notify_dirty`. Any other form, and one that holds no changes, cancels at once. Every other event
  is gervaz's own.
  """
  use MishkaGervaz.Form.Web.Events

  @impl true
  def handle(
        "cancel",
        _params,
        %{assigns: %{notify_dirty: true, form_state: %{dirty?: true, static: form}}} = socket
      ) do
    send(self(), {:document_cancel_form, form.id, form.resource})
    {:noreply, socket}
  end

  def handle(event, params, socket), do: super(event, params, socket)
end
