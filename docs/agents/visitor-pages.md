# Pages a visitor sees

Every page a visitor sees is a page of the site: a runtime page made of blocks its owner edits in the page builder, brought by the
installer. Read this before a visitor sees anything of Mishka Document. The ones to read: this repo, `mishka_blog`, and
`mishka_commerce/lib/mishka_commerce/storefront/`.

Three pages, written by `MishkaDocument.Provision` when the documentation is installed on a site: the list of documents, a document, and a page of
one. A document with an address of its own gets two more, for itself and its pages (`ensure_address!/3`). They are made of the eleven
components of the kit (`usage-rules/api.md`) and are fed by `MishkaDocument.PageSource`. The share cards are a visitor's too, and no page.

## What the CMS has

Hard rule 30 in full. **Use what the CMS has**: the log is Activity, notices go through
`MishkaCmsCore.Notify.deliver/2`, emails through `MishkaCmsCore.Mail`, the Overview cards are
`MishkaCmsCore.Dashboard.Widget` widgets, people and permissions are the CMS's. A public page is
kit components on an installer-made CMS page, never a public LiveView nor a controller that
draws HTML (every page a visitor sees is a page of the site).

## The parts

| Part | What it does |
|---|---|
| the pages, blocks and words of a fresh site | written by `Provision`, only what is missing |
| where a page is | found by the `record` in the page's `extra`, never by its path: the owner may move it |
| what a page reads | a plugin on `runtime:page:source`, read once for its head, frame and blocks |
| who looks | one shape: the language, the person, the site |
| head, frame, sitemap | plugins |

An address of our own answers only with a press (`POST`, then 303), a hop, a redirect or a file. The one exception here is
`/_preview/doc-example/…` (`lib/mishka_document_web/routes.ex`): it draws an example of a page alone, for the frame the page shows it in.

## Change a block

1. The bundle, `priv/cms_ui_kits/mishka_document.json`, is the only copy of a block: its template, its code, its styles and what an owner may set
   (`attrs`). There is no source folder and no build task.
2. Change one component there and nothing else of the file, and raise the version. `test/mishka_document/kit_test.exs` and
   `test/mishka_document/live_components_render_test.exs` hold it.
3. A new sentence is `t("...")` in English, and nothing more: a site gets a row for it in each
   of its languages, to translate on the CMS page Translations.
4. A site that is there keeps its own block until its owner takes the new one, in the CMS's own window
   "check and repair". A block somebody edited is changed only when they tick it.

A block here is a live component that runs its own reads, so an owner can put it on any page: `public_` actions, as the visitor, in the
site it was installed for. It calls no module of this extension, since it is data a site may edit. What a page's head, frame and blocks
all need is read once by `MishkaDocument.PageSource` and handed to it. The five pieces read nothing. A new fact a block needs is a public
calculation of the resource, never a rule in its template.

## In which language

- A slug belongs to one edition: a document is looked for by its slug in the page's language, and a list shows the documents written in it.
- The language switcher of the header names only the languages a document, or the page of it, has an edition in, each at its own
  address (`MishkaDocument.Plugins.PageFrame`).
- A language falls back as the CMS says (`TranslationsState.chain/2`), never by cutting a code at its dash: `zh-Hant` is not `zh`.

## What must stay true

1. Every read of a visitor goes through `public_*` actions with the visitor as `actor`. `authorize?: false` is only for counts of
   things that are no secret.
2. A public field a guest may not read is closed with `field_policies` and cannot be filtered or sorted by ([ash.md](ash.md)).
3. An address never fails and never tells: an unknown parameter is not read.
4. What a plugin keeps back is nowhere: page, list, search, feed, sitemap, rich data. All of them ask one function.
5. A page works with no JavaScript as far as looking goes, right to left, dark, at 360 px, and by the keyboard.
6. A page opened by a key changes nothing on a `GET`, and its headers keep it out of caches and indexes.

## What a page reads

A page is read twice for each visit, for its HTML and for its socket, so a query here counts double.

- **What two of its parts need is read once** in the source. It lives as long as the page is looked at and no longer.
- **A list costs the same for one row and for a hundred.** A list counts what there is only when its first page is full, and stops
  counting at a thousand.
- `with_queries/1` of `DataCase` counts the queries of a read. When a new block has to read, prove what it costs with it.

## Traps

- A block that keeps state draws one plain HTML tag at its root: put what has an `:if` inside a `<div class="contents">`. A form with
  `phx-change` has an id, or what was typed is lost with the connection.
- An order that adds up something for each row reads a large site row by row. Add up once for the site.
- A search index is used only when the query asks the same expression letter for letter. A changed SQL function is a new version of
  the extension and a new index.
- A page and a component are compiled into modules of the node: a test that draws one is `async: false`.
- A field with `filterable? false` cannot stand in the `where` of a trigger or in a plugin's filter, not even without a policy: the
  job then fails and says so only in the log. A field only a job reads is `public? false`.
- What is kept in memory for a site is dropped by a notice: a test that writes around the actions sees the old value.
