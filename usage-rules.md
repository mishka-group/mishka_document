# Mishka Document usage rules

For who builds on Mishka Document inside a Mishka CMS: a host, a plugin or another extension.
It keeps a site's documents, their versions, pages, notes, drafts, tags and issues, and brings the page components and sample pages a
reader sees them on. Its Ash domain is `MishkaDocument`. In code and in the API a document is a `Workspace` and a page is a `Section`.

## Rules

- Reach it through the actions of its resources and the events below; never write its tables, and never set a status
  yourself: `:publish` and `:mark_as_latest` move a version, `:mark_resolved`, `:mark_closed` and `:reopen` an issue.
- Name the site: an action runs with `tenant: site_id` and the acting user as `actor`. Only a master, a user with no site, runs a
  `master_` twin with no tenant.
- `admin:dashboard:document:workspace` is for documents, versions and their lineage, `admin:dashboard:document:section` for pages, notes, drafts,
  tags and issues. The admin JSON:API has the same two under `admin:api:document:`.
- A visitor reads through the `public_` actions, with the visitor as `actor`: they leave out what is not published or approved and what
  the reader may not open.
- A version's delete is a real one, with its pages, its notes and the versions cloned from it.
- A plugin's payload may hold personal data: keep it out of logs.

## More

- [usage-rules/events.md](usage-rules/events.md): every event and what a plugin is handed.
- [usage-rules/settings.md](usage-rules/settings.md): the settings.
- [usage-rules/api.md](usage-rules/api.md): components, public functions, routes.
