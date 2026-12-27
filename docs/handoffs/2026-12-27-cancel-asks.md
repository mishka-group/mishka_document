<!--
SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>

SPDX-License-Identifier: Apache-2.0
-->

# A form's Cancel asks before it loses what was typed

- **Done:** Cancel of every dashboard form asks "Discard your changes?" once something is typed or chosen, as the close button and
  Escape of its window do. With nothing new it closes at once.
- **How:** the form names `CancelAsks` for its `events`. It tells the page instead of cancelling, and `FormWindow` asks. Discard
  starts the form over and tells the page `{:form_cancelled, resource}`, which closes the window as before.
- **Decided:** the page asks, not the form: a question of the form's own would be the second one on an Escape, which every window
  of the page hears.
- **Decided:** the form's `on_cancel` hook is not run after Discard. In every form here it changes nothing; it stays, since gervaz
  tells the page of a Cancel only where the hook is.
- **Decided:** the module is this package's own, as the released `mishka_cms_core` (0.0.11-alpha.2) has none. Once this package
  needs a core with `MishkaCmsCoreWeb.Live.Admin.CancelAsks`, name that one and drop this one with its clause in `FormWindow`.
- **Checks:** `form_windows_test.exs`, every window. Not opened in a browser.
- **Files for agents:** `CHANGELOG.md`, `TODO.md` and `docs/agents/extension-wiring.md` updated. No guess, no ADR, no migration.
- **Next:** the line in `TODO.md`, after core's release.
- **Questions for the owner:** none.
