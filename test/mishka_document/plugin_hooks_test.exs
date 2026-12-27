# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.PluginHooksTest do
  @moduledoc """
  The reusable plugin-hook notifier on this extension's resources really does dispatch
  `document:<resource>:after_<action>` when the real Ash action runs — asserted end to end through the
  live `MishkaInstaller` event engine, not by inspecting the notifier.

  See `MishkaCmsCore.PluginHooksTest` for the same proof on the library's own resources.
  """
  use MishkaDocument.DataCase, async: false

  import MishkaDocument.Test.Factory

  alias MishkaCmsCore.Runtime.Resources.Changes.PluginBeforeHook
  alias MishkaDocument.{Note, Section}
  alias MishkaDocument.Test.Plugins.{RefusesBanana, SectionAfterCreate}
  alias MishkaInstaller.Event.{Event, EventHandler}

  @event "document:section:after_create"

  setup do
    Process.register(self(), :__plugin_hook_probe__)
    register_plugin(SectionAfterCreate, @event)
    on_exit(fn -> Event.unregister(:name, SectionAfterCreate, false) end)
    :ok
  end

  test "section :create dispatches document:section:after_create" do
    section = create_section!()
    id = section.id

    assert_receive {:document_section_after_create, ^id, _meta}
  end

  describe "a page or a note is asked about before it is made" do
    setup do
      asked = [
        {RefusesBanana.Section, "document:section:before_create"},
        {RefusesBanana.Note, "document:note:before_create"}
      ]

      for {module, event} <- asked, do: register_plugin(module, event)

      on_exit(fn ->
        for {module, _event} <- asked, do: Event.unregister(:name, module, false)
      end)

      page = create_section!()
      # What the pages of the setup were asked is not what a test waits for.
      flush()
      site_id = page.site_id

      %{
        site_id: site_id,
        note: %{section_id: page.id, content: "Words"},
        page: %{
          workspace_version_id: page.workspace_version_id,
          slug: "asked-#{System.unique_integer([:positive])}",
          language: "en"
        },
        admin: create_user_with_permissions!(["*"], site_id: site_id),
        master: create_user_with_permissions!(["*"])
      }
    end

    for {resource, what} <- [{Section, :section}, {Note, :note}] do
      @resource resource
      @what what

      test "a site admin's #{what}", %{site_id: site_id} = ctx do
        make = fn title ->
          attrs = ctx |> attrs(@what) |> Map.put(:title, title)
          Ash.create(@resource, attrs, tenant: site_id, actor: ctx.admin)
        end

        assert {:error, refused} = make.("One banana")
        assert Exception.message(refused) =~ "No banana here."
        assert_received {:asked, @what, "One banana", ^site_id}

        assert {:ok, %{title: "One apple"}} = make.("One apple")
        assert_received {:asked, @what, "One apple", ^site_id}
      end

      # The `event:` that names the twin came to the core with `save_event_name/1`.
      @before_hook Code.ensure_loaded!(PluginBeforeHook)
      @tag skip: not function_exported?(@before_hook, :save_event_name, 1)
      test "a master's #{what}, once and with the site it is for", %{site_id: site_id} = ctx do
        make = fn title ->
          attrs = ctx |> attrs(@what) |> Map.merge(%{title: title, site_id: site_id})
          Ash.create(@resource, attrs, action: :master_create, actor: ctx.master)
        end

        assert {:error, refused} = make.("One banana")
        assert Exception.message(refused) =~ "No banana here."
        assert_received {:asked, @what, "One banana", ^site_id}

        assert {:ok, %{title: "One apple"}} = make.("One apple")
        assert_received {:asked, @what, "One apple", ^site_id}
        refute_received {:asked, _what, _title, _site_id}
      end

      test "a master's #{what} fires the event of a site admin's" do
        hooks =
          for %{change: change} <- Ash.Resource.Info.action(@resource, :master_create).changes,
              {PluginBeforeHook, opts} <- [unwrapped(change)],
              do: opts

        assert hooks == [[event: :create]]
      end
    end
  end

  # The event log of Document stands around each change, so a replay of an event runs none.
  defp unwrapped({AshEvents.Events.ReplayChangeWrapper, [change: %{change: change}]}), do: change
  defp unwrapped(change), do: change

  defp attrs(ctx, :section), do: ctx.page
  defp attrs(ctx, :note), do: ctx.note

  defp flush do
    receive do
      {:asked, _what, _title, _site_id} -> flush()
    after
      0 -> :ok
    end
  end

  defp register_plugin(module, event) do
    {:ok, _} =
      Event.write(%{
        name: module,
        event: event,
        extension: :mishka_installer,
        status: :started
      })

    :ok = EventHandler.do_compile(event, :start, false)
  end
end
