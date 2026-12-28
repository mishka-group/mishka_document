# Known gaps

A gap (something that cannot be done yet, or a proposed decision the code does not follow) has a line here. Delete the
line and every mention of the gap in the commit that fixes it.

- [ ] The shared checks of my-ai-project-setup (its own Credo checks, Credence, the policy check, the usage-rules links, recon and erlfmt as dependencies) are not here yet; then docs/guardrails.md gets their rows.
- [ ] A `before_` event does not refuse when its plugin raises or cannot run (hard rule 26): the core's `PluginBeforeHook` does that only for `event: :save`. It concerns `document:section:before_create` and `document:note:before_create`.
- [ ] A master's own new page or note is not asked about with the released mishka_cms_core, whose hook knows no `event:` yet: raise the requirement to the release that has mishka-group/mishka_cms_core#249, then drop the `@tag skip` in `plugin_hooks_test.exs`.
- [ ] No step emits telemetry of its own yet (hard rule 20): a clone of a version and the making of a page's source are the first ones worth watching.
- [ ] One form is written by hand (hard rule 6): `lib/mishka_document_web/templates/document_card.ex`.
- [ ] One `defstruct` stands outside guarded_struct (hard rule 13): `lib/mishka_document/page_source.ex`.
- [ ] The event log counts a day in UTC, not in the site's time zone (`MishkaDocument.Resources.Helpers.DayMarks`): the core's `MishkaCmsCore.Runtime.TimeZones` has the day of a moment from core 0.0.11 on ([core#255](https://github.com/mishka-group/mishka_cms_core/issues/255)).
- [ ] bcrypt_elixir (`mix.exs`): raise to ~> 4.0 after ash_authentication allows bcrypt_elixir ~> 4.0
- [ ] `MishkaDocumentWeb.Live.Admin.Dashboard.FormWindow` answers a held link itself: take `MishkaCmsCoreWeb.Live.Admin.Leave` once a `mishka_cms_core` with it is on Hex, and drop `leaving/3`, `decided/2` and the guard.
- [ ] `MishkaDocumentWeb.Live.Admin.Dashboard.CancelAsks` is there for the released mishka_cms_core: name `MishkaCmsCoreWeb.Live.Admin.CancelAsks` in every form once a release has it, and drop this one with its clause in `FormWindow`
