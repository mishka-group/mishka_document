# Events

Every event a plugin can hear is named here, with its payload, in the commit that fires it. A plugin is a
`use MishkaInstaller.Event.Hook, event: "…"` module that its application supervises. `call/1` gets the payload, `call/2` the `meta` too.

## After a write

Told once the write is committed; what a plugin answers is not read. The payload is the record, the `meta` is
`%{actor: …, site_id: …, origin: …}`.

| Event | When |
|---|---|
| `document:<resource>:after_<action>` | any create, update or destroy action of a resource, such as `document:workspace_version:after_publish` or `document:issue:after_mark_resolved` |
| `document:<resource>:after_save` | any create or update of a resource, whatever the action |

`<resource>` is `workspace`, `workspace_version`, `workspace_version_lineage`, `workspace_follower`, `section`, `section_draft`, `section_tag`,
`section_view`, `section_bookmark`, `note`, `note_draft`, `tag`, `issue` or `issue_comment`. A master's action has its own name:
`after_master_update`. The event log fires none.

## Before a write and before a read

| Event | When | Payload |
|---|---|---|
| `document:section:before_create` | a page is created, by a site's admin or by a master; a page of a cloned version is not asked about | the changeset; a plugin answers it, changed or with an error, which refuses the page. A plugin that raises refuses nothing |
| `document:note:before_create` | a note is created, by a site's admin or by a master; a note of a cloned version is not asked about | the changeset, as above |
| `document:section:query_public_list` | a visitor lists pages | the `Ash.Query`, with `%{actor: …, site_id: …}` as `meta`; a plugin answers it, narrowed or sorted. It runs on every visit: keep it cheap |
| `document:section:render_content` | a page's text is drawn (`:rendered_content`) | `%{html: …}`; a plugin answers it with other HTML |

## Of the documentation itself

| Event | When | Payload |
|---|---|---|
| `document:workspace:admin_actions` | a document's card is drawn in the admin | `%{site_id:, workspace:, version:, actor:, actions: []}`; a plugin adds `%{id:, label:, icon:, component:, assigns:}` (`MishkaDocumentWeb.AdminActions`) |
| `document:page:extras` | a page is drawn, and each card of a contents page with `card: true` | `%{site_id:, document:, version:, page:, header: [], tabs: []}`; a plugin adds links to the header, or tabs (`MishkaDocument.Kit`) |
| `document:page:seo` | the head of a documentation page is made | the head; the `meta` has `site_id`, `document`, `version`, `page` and `url`; a plugin answers the head, changed (`MishkaDocument.Plugins.PageSeo`) |
| `document:version:cloned` | a version was cloned, once its write is committed | `%{version_id:, source_version_id:, workspace_id:, site_id:, pages:, notes:, tags:}`, where the last three say which new id each old one got |
| `document:version:detached` | a version was cut from the one it was cloned from | `%{version_id:, source_version_id:, workspace_id:, site_id:, pages:}` |

The moduledoc of the module that fires each of them has a whole small plugin.

## Names that are no events

`MishkaDocument.Plugins.AgentActions` names each action an agent may call `document:<resource>:<action>`, and two more places write such
names whole: `document:workspace:public_list`, `document:workspace:public_get`, `document:section:public_list` and
`document:section:public_get` are the reads the CMS hub may offer without a sign-in (`MishkaDocument.Plugins.HubTools`);
`document:workspace_version:publish`, `document:section_draft:update`, `document:note_draft:update` and `document:workspace:stats` are ones
that keep a receipt or are shown in a moduledoc (`MishkaDocument.Plugins.AgentOperations`). No plugin hears them.
