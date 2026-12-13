# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocumentWeb.Live.Admin.Dashboard.Home.StatsLive do
  @moduledoc """
  The row of figures across the top of the Documents dashboard, read through the documents'
  `:stats` action (`MishkaDocument.Resources.Actions.Stats`) as the admin looking at it — a master
  across every site with `:master_stats`, a site admin on their own:

    * **Total Documents** — the documents (`MishkaDocument.Workspace`), and how many were added in
      the last seven days;
    * **Contributors** — the accounts the event log (`MishkaDocument.EventLog`) has writing a
      document, a version, a page, a note or a draft of either, and how many did in the last day;
    * **Completion** — the share of pages (`MishkaDocument.Section`) both their reviews approve;
    * **Last Updated** — when a document or a page was last changed.

  A figure is drawn only when its records are the admin's to read: Completion needs the section
  area, and Last Updated reads the pages only for an admin holding it.

  A live component of its own because it has its own read: it runs after the page is drawn
  (`assign_async`), so a slow count never holds the dashboard, and each figure is a `card/1`.
  Sending it `refresh: true` reads them again, keeping the figures shown until the new ones arrive.

      <.live_component module={StatsLive} id="document-stats" current_user={@current_user} />
  """
  use Phoenix.LiveComponent
  use Gettext, backend: MishkaCmsCore.Gettext

  import MishkaCmsCore.CoreComponents, only: [icon: 1]

  alias MishkaCmsCore.Accounts.User
  alias MishkaCmsCore.Dashboard.Widget
  alias MishkaCmsCore.Localized
  alias MishkaDocument.Workspace

  @impl true
  def update(%{refresh: true}, socket), do: {:ok, load(socket)}

  def update(assigns, socket) do
    socket = assign(socket, id: assigns.id, current_user: assigns.current_user)

    {:ok, if(socket.assigns[:stats], do: socket, else: load(socket))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id={@id}
      data-role="kpis"
      class="mb-4 grid grid-cols-4 gap-3 max-[980px]:mb-5 max-[980px]:grid-cols-2! max-[560px]:grid-cols-1!"
    >
      <.async_result :let={cards} assign={@stats}>
        <:loading>
          <div
            :for={_ <- 1..4}
            data-role="kpi-loading"
            class="h-[118px] animate-pulse rounded-[15px] border border-[#ecebe6] bg-[#faf9f6]"
          >
          </div>
        </:loading>
        <.card :for={card <- cards} {card} />
      </.async_result>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, required: true
  attr :tone, :string, required: true
  attr :value, :string, required: true
  attr :note, :string, required: true
  attr :note_tone, :string, required: true

  @doc "One figure: its icon and label, the figure, and a line under it."
  def card(assigns) do
    ~H"""
    <div
      id={"document-stat-#{@id}"}
      data-role="kpi"
      class="rounded-[15px] border border-[#ecebe6] bg-white p-4 shadow-[0_1px_2px_rgba(30,28,24,0.04)]"
    >
      <div class="flex items-center gap-2">
        <span class={["grid size-7 flex-none place-items-center rounded-lg", @tone]}>
          <.icon name={@icon} class="size-[15px]" />
        </span>
        <span class="text-[10.5px] font-semibold uppercase tracking-[0.04em] text-[#a8a5a0]">
          {@label}
        </span>
      </div>
      <div
        data-role="kpi-value"
        class="mt-[11px] font-['Space_Grotesk'] text-[28px] font-semibold tracking-[-0.03em] text-[#17161a]"
      >
        {@value}
      </div>
      <div data-role="kpi-note" class={["mt-[3px] text-[11px] font-semibold", @note_tone]}>
        {@note}
      </div>
    </div>
    """
  end

  @doc """
  The figures `user` may read, in the order they are drawn, each as `card/1` takes it.

  They come from the documents' `:stats` action (`:master_stats` for a master,
  `MishkaDocument.Resources.Actions.Stats`), the one an agent reads them through.
  """
  @spec cards(User.t()) :: [map()]
  def cards(user) do
    user
    |> stats()
    |> drawn()
  end

  defp stats(%User{site_id: nil} = user) do
    Workspace
    |> Ash.ActionInput.for_action(:master_stats, %{}, actor: user)
    |> Ash.run_action()
  end

  defp stats(user) do
    Workspace
    |> Ash.ActionInput.for_action(:stats, %{}, actor: user, tenant: user.site_id)
    |> Ash.run_action()
  end

  defp drawn({:ok, %{documents: documents, pages: pages, contributors: contributors}}) do
    [
      documents(documents),
      contributors(contributors),
      completion(pages),
      last_updated(documents, pages)
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp drawn({:error, %Ash.Error.Forbidden{}}), do: []

  defp load(socket) do
    user = socket.assigns.current_user

    MishkaGervaz.Messages.assign_async(socket, :stats, fn -> {:ok, %{stats: cards(user)}} end)
  end

  defp documents(%{total: total, added: added}) do
    %{
      id: "documents",
      label: gettext("Total Documents"),
      icon: "hero-document-text",
      tone: "bg-[#eeedfb] text-[#5b57d6]",
      value: Localized.number(total),
      note: gettext("+{$count} this week", count: Localized.number(added)),
      note_tone: if(added > 0, do: "text-[#1f9d6b]", else: "text-[#8a877f]")
    }
  end

  defp documents(nil), do: nil

  defp contributors(%{total: total, active: active}) do
    %{
      id: "contributors",
      label: gettext("Contributors"),
      icon: "hero-users",
      tone: "bg-[#eeedfb] text-[#5b57d6]",
      value: Localized.number(total),
      note: gettext("{$count} active in the last day", count: Localized.number(active)),
      note_tone: "text-[#8a877f]"
    }
  end

  defp contributors(nil), do: nil

  defp completion(%{total: total, approved: approved}) do
    %{
      id: "completion",
      label: gettext("Completion"),
      icon: "hero-check-circle",
      tone: "bg-[#fbf1df] text-[#cf8a24]",
      value: percent(approved, total),
      note:
        gettext("{$approved} of {$total} pages approved",
          approved: Localized.number(approved),
          total: Localized.number(total)
        ),
      note_tone: "text-[#8a877f]"
    }
  end

  defp completion(nil), do: nil

  # Last Updated needs the documents; the pages count only for an admin who may read them.
  defp last_updated(nil, _pages), do: nil

  defp last_updated(%{updated_at: document_at}, pages) do
    [document_at, pages && pages.updated_at]
    |> Enum.reject(&is_nil/1)
    |> last_changed()
  end

  defp last_changed([]), do: last_updated_card("—", gettext("Nothing written yet"))

  defp last_changed(changed) do
    at = Enum.max(changed, DateTime)
    last_updated_card(Widget.relative_time(at), Localized.date(at, :yMMMd))
  end

  defp last_updated_card(value, note),
    do: %{
      id: "last-updated",
      label: gettext("Last Updated"),
      icon: "hero-clock",
      tone: "bg-[#f2f1ec] text-[#6d6a63]",
      value: value,
      note: note,
      note_tone: "text-[#8a877f]"
    }

  defp percent(_approved, 0), do: "—"
  defp percent(approved, total), do: "#{round(approved * 100 / total)}%"
end
