# The map: our repos, and where a file goes

Two questions: **which repo** holds the thing, and **which folder** of this one. Read it before you add a file, a folder or a
dependency, and before you write something another repo may have already.

## The repos

All on `https://github.com/mishka-group/<name>`. To read one: a sibling checkout (`../<name>`) first, then `deps/<name>`, then GitHub.

| Repo | What it is for | Go there when |
|---|---|---|
| **The CMS** | | |
| `mishka_cms` | the Phoenix app that people run: config, installed extensions, demo image, the shared CI workflows | wiring an extension in, CI |
| `mishka_cms_core` | the engine: sites (tenants), accounts, permissions, settings, runtime pages and components, translations, mail, notifications, jobs | anything every extension needs; the reference for patterns |
| `mishka_cms_builder` | the visual editor of pages, layouts and components | the canvas, its panels, drag and drop |
| **Extensions of the CMS** | | |
| `mishka_blog` | posts, bloggers, comments, ratings, feeds | the reference for an extension |
| `mishka_document` | versioned docs in many languages, with reviews | the reference for an extension |
| `mishka_automation` | workflows, AI models and agents, MCP, channels, knowledge | anything with AI: other extensions ask it |
| `mishka_commerce` | the shop: products, stock, carts, orders | selling; still being built |
| `mishka_cms_migration` | brings a WordPress site into the CMS | imports from another system |
| `mishka_cms_auth_google`, `_github`, `_slack`, `_discord` | one sign-in provider each, as a plugin | the smallest real examples of a plugin |
| **Libraries, usable without the CMS** | | |
| `mishka_installer` | plugins, events and hooks | an extension point |
| `mishka_gervaz` | admin tables and forms as a DSL on Ash resources | a table, a form, a field type, an error a person sees |
| `guarded_struct` | structs with validation, sanitizing and nesting | the shape of an input, an option or an answer |
| `mishka_pay` | payments: Stripe, PayPal, more as plugins | any payment; the model for a package's `mix ci`, `AGENTS.md` and test kit |
| `mishka_slug` | slugs that keep the script of the language | an address made from a title |
| `mishka_chelekom` | UI components for Phoenix and LiveView | a component; also how we write Igniter tasks |

Private repos are not listed here, since this page may stand in a public one.

### Who depends on whom

```
guarded_struct
  ├─ mishka_installer ── mishka_pay
  ├─ mishka_slug
  └─ mishka_chelekom
mishka_gervaz

mishka_cms_core          uses installer, guarded_struct, gervaz, slug; so do most extensions
  ├─ mishka_cms_builder
  ├─ mishka_cms_auth_*
  └─ the extensions      blog, document, automation, migration; commerce also uses pay
        └─ mishka_cms    the host; ships with the builder, blog, document and the sign-ins
```

A dependency points up in this tree, never down: the core knows no extension, and a library knows no CMS. What two extensions
share goes into the core or a library. One extension reaches another as an optional dependency only: through its events, or with
modules that are compiled only when the other one is there. Such optional ones today: automation knows the builder, migration the blog.

## This project

```
mishka_document/
├── AGENTS.md                    the rules, read first; CLAUDE.md, GEMINI.md, .cursorrules only point to it
├── README.md                    what a person gets, how to install
├── GLOSSARY.md                  one word for one idea
├── FRICTION.md  TODO.md         what an agent had to guess; the known gaps
├── CHANGELOG.md  SECURITY.md
├── usage-rules.md, usage-rules/ for who builds on this package; ships with it
├── dependency-rules.md          how to find the rules of the dependencies
├── mix.exs                      siblings through mishka_dep/2; the `ci` alias
│
├── lib/
│   ├── mishka_document.ex       MishkaDocument: the Ash domain, its JSON:API routes and its code interfaces
│   ├── mishka_document/             what it does, no web
│   │   ├── application.ex       supervises the plugins it lists in plugins/0 and the highlighter
│   │   ├── repo.ex              AshPostgres.Repo of the suite; installed_extensions matches the host's
│   │   ├── provision.ex         what a site gets at install: the permission names, the kit, three sample pages, a snippet
│   │   ├── kit.ex               where the UI kit is, and what each of its components is
│   │   ├── page_source.ex       what a documentation page reads, once for its head, frame and blocks
│   │   ├── address.ex           where a document and each of its pages are read
│   │   ├── content_text.ex  share_cards.ex  workspace_accent.ex  workspace_scope.ex
│   │   ├── resources/           one file a resource, fifteen of them; the code they use in __actions/, __calculations/,
│   │   │                        __changes/, __helpers/, __mixins/, __preparations/, __validates/
│   │   ├── plugins/             one file a plugin (use MishkaInstaller.Event.Hook), but the widgets and their settings
│   │   ├── dashboard/           scope.ex, whose rows a figure may count; widgets/: cards of the CMS overview
│   │   └── dev/                 generator.ex (Ash.Generator) and seeds.ex
│   └── mishka_document_web/         what is seen; may call the part above, never the other way
│       ├── routes.ex            @behaviour MishkaCmsCore.ExtensionRouter: the admin pages and the example preview
│       ├── sidebar_menu.ex      the "sidebar:menus" plugin: the menu entry, each page's permission written once
│       ├── admin_actions.ex     what a plugin adds to a document's card
│       ├── ash_json_api_router.ex
│       ├── example_preview_controller.ex, live/example_preview.ex   an example of a page, drawn alone in a frame
│       ├── live/admin/dashboard/<page>/   index.ex and index.html.heex, one thin LiveView a page
│       └── templates/           one mishka_gervaz template a list
├── priv/cms_ui_kits/mishka_document.json   the UI kit: its eleven components, the only copy of them
├── config/                      only to run and test this repo alone
├── test/
│   ├── mishka_document/  mishka_document_web/   the same paths as lib/
│   └── support/                 test router, endpoint, ConnCase, DataCase, Factory, test plugins (plugins/)
│
├── docs/
│   ├── INDEX.md                 every page, start here
│   ├── STRUCTURE.md             this page
│   ├── principles/              how we write Elixir in any project
│   ├── agents/                  how it is done in a CMS extension, one topic a page
│   ├── adr/                     decisions, with their reasons
│   ├── artifacts/  handoffs/    illustrated guides; work passed on
│   └── REVIEW.md  contracts.md  guardrails.md
├── .claude/
│   ├── skills/                  the steps of a job
│   ├── hooks/                   stops commands that lose work
│   └── settings.json            what an agent may do
├── .github/                     CI, thin callers of the shared workflows
├── .githooks/                   the check before a commit, the notes before a push
└── LICENSES/  REUSE.toml        the licence of each file
```

### Resources: two layouts, both agreed

| | Everything in one place | One folder per area |
|---|---|---|
| Who | `mishka_blog`, `mishka_document` | `mishka_commerce` |
| Resources | `resources/<resource>.ex`, with `resources/__changes/` and the like | `<area>/<resource>.ex`, with `<area>/__changes/` and the like |
| Hooks | `plugins/`, since these repos have no plugin kinds of their own | `hooks/` for all, `<area>/hooks/` for one area |
| Domain, routes, menu | one file each | each area has `area.ex`, and the shared files only fold them |
| Choose it when | a few resources, one builder | many areas, several builders at once; the reason is in the decision "one folder per area" |

`mishka_automation` stands between them: a large `resources/`, and a folder for each area's other code. Keep to the layout the repo has.

## Pages a visitor sees: the runtime

They are rows of the site and not files, so its owner can edit them. The core keeps them in `runtime/`:

| Folder of core's `runtime/` | Holds |
|---|---|
| `resources/` | the rows: pages, layouts, components, translations, UI kits, media, sites, settings |
| `compilers/`, `handlers/` | make modules of those rows, install and upgrade kits |
| `states/` | the caches each visit reads |

The host shows them with one LiveView, `MishkaCmsWeb.RuntimeLive`. What an extension gives:

1. **Blocks**: the UI kit in `priv`.
2. **Starting pages**: a list in `provision.ex`. An admin's "set up" writes only what the site is missing and updates nothing.
3. **What a page reads**: a hook on `runtime:page:source`.
4. **Words**: English, registered as the site's translations.

The rules for them: [agents/visitor-pages.md](agents/visitor-pages.md).

## Where does it go?

| You have | It goes to |
|---|---|
| a rule about data | the resource, as a validation, a change or a policy |
| code one part uses | that part's `__` folder |
| code two parts use | the closest folder that holds both; the table of helpers has the details |
| an admin page | `live/admin/dashboard/<page>/`, its route and its menu entry |
| something a visitor sees | a component of the UI kit under `priv` (tree above), never a LiveView or a page route; a route only for an action: a form `POST`, a return from a payment |
| a point where others may join in | an event: its name once, as `event/0` of the module that fires it, and its line in `usage-rules/events.md` |
| a rule for agents | the page of its topic; one line in `AGENTS.md` only when every task needs it |
| a reason somebody will ask for | a decision in `adr/` |

How a folder with `__` names its module, the rules for helpers, and the trees of the core, the builder and the host: the
`mishka-code-design` skill, `references/structure.md`.
