# Write a plugin

For who adds something to Mishka Document from another package, and for Mishka Document when it adds something to another extension. A plugin is
one or more modules in a package of its own. Each joins an extension at one name, and the other side is not changed: with the
package removed, nothing of it is left. How Mishka Document fires its own events: [events-and-plugins.md](events-and-plugins.md).

What Mishka Document gives other extensions, each one plugin in `lib/mishka_document/plugins/`:

| Plugin | For |
|---|---|
| `agent_actions.ex` | every action, as a tool of an agent and a step of a workflow (`agent:actions`) |
| `agent_operations.ex` | the writes that keep a receipt (`agent:operations`) |
| `hub_tools.ex` | the public reads the CMS hub may offer without a sign-in (`hub:tools`) |
| `knowledge_sources.ex` | the published pages, for a search of Mishka Automation's Knowledge (`knowledge:sources`) |

All four are plain data, so the documentation depends on neither the hub nor Automation. What it takes itself: `usage-rules/events.md`.

## A plugin of this extension

1. Pick the event it joins: `usage-rules/events.md` has every name with its payload.
2. Write the module: `use MishkaInstaller.Event.Hook, event: …` and `call/1`, or `call/2` for one that reads the `meta`.
3. Prove it with a test that runs the real action. The plugins of our own tests, in `test/support/plugins/`, are small ones to copy.
4. Let the application of the package supervise the module, as every mishka_installer plugin. That is the whole registration.

Mishka Document has no kind of plugin with a contract of its own. A package that wants one asks of every plugin the same things
(`mishka_commerce/lib/mishka_commerce/plugin/`):

| Option | What it is |
|---|---|
| `key:` | Its own name: the package, a dot and a word (`my_package.points`). It never changes: a site's switch is kept by it |
| `label:` | The name a page shows |
| `summary:` | One sentence on what it does |
| `plugin:` | The key of the plugin it is a part of, when several modules have one switch |
| `on_by_default:` | Whether a site that never touched the switch has it on |
| `priority:` | Where it comes among the plugins of its name, low first |
| `settings:` | The guarded_struct a site fills in on the plugin's page |
| `always_on:` | No site may turn it off: another part stands on it |
| `maker:` | Who made it |
| `mark:` | What it is drawn with: `image`, a path the site serves, before `icon` with its `colour` and `ink` |

The label and the summary are written as plain English texts and translated when drawn.

**Several modules, one plugin.** One module has the plugin's own `key`, with its `label`, `mark`, `maker` and `settings`. Every
other module has a key of its own and names the first with `plugin:`. They are one entry with one switch: off takes all of them away,
in that site alone.

## What a plugin is held to

- **It never acts for another site.** Every call, job and query carries the `site_id` it was given.
- **It never writes in a question.** That is asked before the change and may be refused by the next plugin. In an extension with a
  runner, one that is late, raises or answers something else **refuses**; here it is passed over ([events-and-plugins.md](events-and-plugins.md)).
- **It never counts on a notice to arrive.** It runs once, after commit, and is lost when the server stops. Queue a job in it
  when missing one matters, and make the job safe to run twice.
- **It never writes a person down.** No email, name, address or payload in a log, an error, telemetry or a job's arguments:
  carry ids and read the record again.
- **It never keeps a secret in the open**: it goes into a `:secret` setting of the site, and no page shows it again.
- **It never calls a function without a `@doc`, or a resource with `authorize?: false`**, and listens to no Ash signal or internal
  hook of another extension: they change with no word.
- One that raises never takes a page down with it: the installer goes on without its answer.

## What another package reads

`usage-rules.md` says in its first lines what the package keeps, the words it uses, and a table "You want to / Read". Every event,
place and kind is there before anybody builds on it; one that nothing fires yet says **not yet**.

## A plugin for another extension

The dependency is optional: Mishka Document compiles and runs without it. One module holds every call to it, says
`@compile {:no_warn_undefined, TheirModule}` and asks `Code.ensure_loaded?/1` first:

```elixir
defmodule MishkaDocument.Tagging do
  @compile {:no_warn_undefined, MishkaAutomation.API}

  def available?(site_id),
    do: Code.ensure_loaded?(MishkaAutomation.API) and MishkaAutomation.API.available?(site_id)
end
```

Where it is absent or off for a site, `available?/1` is false and nothing of it shows: no button, no tab, no dead link. A module
that `use`s one of its contracts is compiled only when the package is there.

### What an agent and a workflow can do with this extension

Every action of a domain becomes a tool of an agent and a step of a workflow, with the policies of the resource, by one module.
The real one is `lib/mishka_document/plugins/agent_actions.ex`, whose moduledoc says which action asks a person first and why:

```elixir
defmodule MishkaDocument.Plugins.AgentActions do
  use MishkaCmsCore.Agent.Actions,
    domains: [MishkaDocument],
    group: "content",
    skip: [...],
    rules: [...]
end
```

The action `:unarchive` of `MishkaDocument.Tag` is then the tool `document:tag:unarchive`. `skip:` keeps an action out, with its reason: a
`system_` action, one that writes a secret. `rules: [{Resource, :action, :person}]` keeps one for a person. A read runs at once; a change asks a person first until
the site sets it to run without asking.

A step type, a template, a check or a block of mishka_automation is a module of its contract and a hook that adds it to its
event:

```elixir
defmodule Steps do
  use MishkaInstaller.Event.Hook, event: "automation:step_types", initial: %{priority: 50}

  @impl true
  def call(%{modules: modules} = data),
    do: {:reply, %{data | modules: modules ++ [MyPackage.Send]}}
end
```

Say the `effect` of a step truthfully: a person is asked, or the step held, by it. A text goes to a model only through a job the
extension names, comes back as a draft, and a person accepts it. **AI only through Mishka Automation** (hard rule 29).
The whole small example is `mishka_automation/test/support/outside_shop/`, explained in `mishka_automation/docs/plugin-in-one-page.md`.
