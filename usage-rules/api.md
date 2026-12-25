# Components, functions and routes

## Components

The kit `mishka_document` holds eleven, installed as rows of the site. `MishkaDocument.Kit` says what each does.

- **Blocks**, which read what they show: `doc-workspace-list`, `doc-section`, `doc-sidebar`, `doc-toc`, `doc-switcher`,
  `doc-section-cards`.
- **Pieces**, which draw what they are given: `doc-workspace-card`, `doc-pager`, `doc-notice`, `doc-callout`, `doc-example`.

A page that shows one record names its kind in its `extra`: `docs:document` or `docs:page`. Such a page is found by that name and never by
its path, which the site's owner may change.

## Functions

| Function | What it does |
|---|---|
| `MishkaDocument.Provision.ensure!/3` | gives a site what the documentation ships and it is missing |
| `MishkaDocument.Provision.ensure_address!/3` | writes the two pages a document with an address of its own is read on |
| `MishkaDocument.Address.paths/1` | the part of the address of each page of a version |

Everything else is an action of a resource of `MishkaDocument`, or one of its code interfaces.

## Routes

| Route | What |
|---|---|
| `/admin/dashboard/document`, and `/workspace-version/<id>`, `/sections/workspace/<id>`, `/sections/<version id>`, `/section-drafts`, `/note-drafts`, `/tags`, `/issues`, `/event-logs` under it | the admin pages |
| `/_preview/doc-example/<kind>/<id>/<index>` | one example of a page, drawn alone for the frame it is shown in |
| `/api/json/v1/master/admin/mishka-document/…`, `/api/json/v1/tenant/admin/mishka-document/…` | the admin JSON:API, for a master and for a site's admin |
| `/api/json/v1/user/mishka-document/…` | the JSON:API of a reader |

The pages a visitor reads are pages of the site and no routes: `MishkaDocument.Provision` writes three of them, `/docs`, `/docs/<document>` and
`/docs/<document>/<page>`.
