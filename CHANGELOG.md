# Changelog for MishkaDocument 0.0.6

- A workspace's, a section's, a note's and their drafts' `seo_tags` hold no head tag that could run a script or send the visitor to another page: every create and update runs the core's `MishkaCmsCore.Runtime.Resources.Validations.SeoTags`, refusing a `<script>`, an `on…` attribute, a `<meta http-equiv="refresh">` or a `javascript:` address with the sentence that names it
- The dashboard's kit check names its kit, `kit: "mishka_document", app: "mishka_document"`, so core's `KitUpgradePanel` compares and upgrades through the `UiKit` actions, a master through their twins, instead of reading the bundle path itself
- Every action of the documentation is declared for agents on the core's `agent:actions` event (`MishkaDocument.Plugins.AgentActions`, beside `AgentOperations` and `HubTools`): 156 tools named `document:<resource>:<action>`, each a tenant action and its `master_` twin, reach 247 of the 295 actions, and the other 48 are skipped with a written reason (the paper trail's history, the cross-site `read_any` reads, the steps of a version's clone and detach, the event log's own writes). Readers see the result of a version's publish and latest mark, a document's, page's, note's and tag's writes and a draft's approval, so those ask a person first; a permanent delete, a version's delete and its detach are a person's alone. Every read, and the page tag's and bookmark's ids, say what they take; a page tag and a bookmark check their ids with guarded_struct. Needs mishka_cms_core with `MishkaCmsCore.Agent.Actions`
- The Documents dashboard's figures are a Workspace action, `:stats`, and its master twin `:master_stats` (`MishkaDocument.Resources.Actions.Stats`), which the page reads and an agent calls as `document:workspace:stats`: a site's documents, pages and contributors, or every site's, each figure `nil` when the caller's area does not reach it; a master asking for one site counts that site's contributors only
- The documentation's public reads are declared on the `hub:tools` event (`MishkaDocument.Plugins.HubTools`), so the CMS hub may offer them in an MCP that needs no sign-in: the active documents and one document by its slug, and their published pages and one page by its id. Each names the fields a stranger may read (`open_fields`), never a lock, a review state or a schema; the read runs with no actor through the action's own filter and `OpenToActor`, so a page of a version or a document that is not published, a private document or page and another site's row are never in the answer. Nothing is open until a master opens the site and an admin picks the tool, and without the hub the event has no listener
- The documentation's words are MessageFormat 2 messages on core's Localize layer (mishka_cms_core#186): a count is worded with each language's own plural forms (`.input`/`.match`), a value inside a sentence is wrapped in bidi isolates on the page, and a share card's version is plain text without them
- The example preview reads in its page's language through `MishkaCmsCore.Runtime.Languages.speak/1`, for Localize and Gettext both
- The admin's dates (a note draft's and a page draft's applied and created times, an issue's date and its comments' times) are written in the admin's language by `MishkaCmsCore.Localized` instead of an English `Calendar.strftime`
- A workspace's, page's, page draft's and tag's language is stored as its canonical BCP 47 tag (`MishkaCmsCore.Runtime.Resources.Changes.CanonicalLanguage`): "PT-br" is saved as "pt-BR" and "iw" as "he", and a value that is not a language, such as "xx", is refused with "is not a language"
- The Language filter of the pages, page drafts and tags lists and the Language box of the workspace, page, page draft and tag forms offer the site's languages, in the site's order, from its settings (`MishkaDocument.Resources.Helpers.Languages`): a site admin and a master who picked a site no longer see the languages of other sites' rows, and a master on All sites sees every site's, or the one the form's Site names. Needs mishka_gervaz's table filter `options` as a function of the table state
- The documentation's JSON:API answers its errors in plain text: the domain names core's `MishkaCmsCore.JsonApiErrors.plain/2` as its `error_handler`, so a refusal such as a workspace translation's ("Its Arabic translation is still live, …") reaches an API client or an agent without the bidi isolates the admin page puts round its values. Needs mishka_cms_core with `MishkaCmsCore.JsonApiErrors`
- Needs mishka_cms_core 0.0.9, mishka_gervaz 0.0.15, mishka_installer 0.1.19, guarded_struct 0.1.12 and mishka_slug 0.0.5 (it updates mint and clears its security alerts); the table filter `options` as a function of the table state is mishka_gervaz 0.0.15's; every dependency is at its latest release, including ash 3.42.0 and ex_dna 1.6.0. igniter stays at 0.8.6 (mishka_cms_core's igniter_css requires `~> 0.8.3`) and bcrypt_elixir at 3.3.2 (ash_authentication requires `~> 3.0`)

# Changelog for MishkaDocument 0.0.5

- The documentation's link is declared once, as the `nav` of `MishkaDocument.Plugins.Installer` (`/docs` behind the page's language): the first install of the documentation on a site, from the installer, the dev seeds or the dashboard's Set up button, adds "Docs" to the site's header menu, once, and the dev sites' `Dev` dropdown lists it from there. The `samples` part no longer carries it. Needs mishka_cms_core 0.0.7
- Every documentation admin page follows the site a master picked in the top bar (`MishkaCmsCore.Accounts.AdminSite`): with one site picked the workspaces, the figures and the setup and check window are that site's alone, so the window no longer starts on the request's site while the top bar names another; with All sites every site's workspaces are listed, each card naming its site. Needs mishka_cms_core 0.0.7
- The documentation offers its pages and sample docs as parts of core's `installer:seed`, and declares its dev and stress seed on core's `dev:seed`
- An event keeps its site in an indexed `site_id` column, and a record's versions are read through one (`version_source_id`, `version_inserted_at`) index
- The version picker searches the workspace's versions and pages them newest first; a master's workspace cards name each workspace's site
- The dashboard's issues panel reads its issues again after the installer is put away
- Needs mishka_cms_core 0.0.8, mishka_gervaz 0.0.14 and mishka_slug 0.0.4; every dependency is at its latest release, including ash 3.39.1, ash_sql 0.9.1, ash_authentication 5.0.0-rc.19 and assent 0.4.0 (the older ones have security advisories)

# Changelog for MishkaDocument 0.0.4

- The check and repair window on the documentation dashboard lists the checks installed extensions add, each under its extension's name, and runs and repairs them as the signed-in admin. It needs mishka_cms_core 0.0.7
- Every dependency is at its latest release, including ash 3.38.1, image 0.74.0 with color 1.0.0, igniter 0.8.6, lazy_html 0.1.15, eqrcode 0.3.0 and db_connection 2.10.3. assent 0.4.0 and bcrypt_elixir 4.0.0 stay behind: ash_authentication requires `~> 0.3.2` and `~> 3.0`

# Changelog for MishkaDocument 0.0.3

- Dependencies updated to hammer 7.6.0, postgrex 0.23.0 and, for development, ex_doc 0.40.5. assent 0.4.0 and color 1.0.0 stay behind: ash_authentication requires `~> 0.3.2` and image requires `~> 0.13`
- Needs mishka_gervaz 0.0.10, whose relation selects open through their `.SearchSelect` hook in place of `phx-focus`, and mishka_cms_core 0.0.5-alpha.17. Every dependency is at its latest release, including joken 2.8.0 and mochiweb 3.6.1
- Pages, notes and their drafts keep a version of every edit. The Sections, Section Drafts and Note Drafts screens open a record's version history, and an admin of the section area restores any of its own versions
- The admin documents page reads its cards' health and maintainer figures in one query per page instead of two per card, the figures across the top in three reads instead of eight, and refreshes them once for a burst of document changes
- Needs mishka_cms_core 0.0.5-alpha.13 (a page's event, info and state handlers keep their code signature with `CODE_SIGNING_KEY` set), mishka_gervaz 0.0.8 and guarded_struct 0.1.7. Every dependency is at its latest release, including ash 3.37.4 and spark 2.7.10
- Agent receipts for the document's writes (`MishkaDocument.Plugins.AgentOperations`, on the core's `agent:operations` event): a version's publish, a page draft's and a note draft's review (approved twice, the page or note it writes is read back from the table, by its id or, for a new one, by its version, slug and language or its page and title), and a page's, note's and workspace's create, update, version restore, archive, unarchive and permanent delete, each with its master twin. `MishkaCmsCore.Agent.Receipts.run/3` returns the receipt beside the result. `ReceiptHook` is on `WorkspaceVersion`, `SectionDraft` and `NoteDraft`, and `UiObserver` on the versions, pages, page drafts and note drafts screens

# Changelog for MishkaDocument 0.0.2

- Public slugs of workspaces, sections, section drafts and tags come from `mishka_slug` instead of `ash_slug`: a title keeps the script of the site languages (Persian stays Persian on a site that publishes `fa`), Latin accents become ASCII, `_` stays and `.`, `!`, `?` are dropped. A title in a script the site does not publish is a form error
- The visual editor now comes from the `mishka_cms_builder` package instead of `mishka_cms_core`. The extension runs on `mishka_cms_core` 0.0.4, `mishka_gervaz` 0.0.3 and `mishka_installer` 0.1.15 from Hex
- A `doc-notice` dropped on a page from the palette says "Nothing here yet." instead of drawing an empty box
- A `doc-section` placed on a page whose address names no document draws nothing for a reader. The line that tells the author what the block needs shows only in the editor and the preview
- The example preview no longer allows a WebSocket source when the Host header carries a port above 65535
- The release runs on Erlang 29.1.2 and Elixir 1.20.5. The temporary OTP 29.0.5 pin is gone
- `igniter_js` is 0.5.2 and every dependency is at its latest release, including `phoenix_html` 4.4.0, which fixes a security advisory, and `jose` 1.11.13, which fixes 8 advisories
- Dependencies are audited with `hex.audit` and `deps.audit`, the workflows use a read-only `GITHUB_TOKEN`, and Dependabot runs weekly
- A workspace version set to `:stable` through an update now gets its `published_at` stamped, like a create does, instead of failing validation

# Changelog for MishkaDocument 0.0.1

- Initial version: [mishka.tools/cms](https://mishka.tools/cms)
