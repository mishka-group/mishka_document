<!--
SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>

SPDX-License-Identifier: Apache-2.0
-->

# The documentation pages' form windows ask before they lose what was typed

- **Done:** `Dashboard.FormWindow` is the one window of workspaces, versions, sections with their notes, section and note drafts, tags, and issues with their comments. It uses core's `Windows` and `Ask` and gervaz's window.
- **Why it was lost:** the forms were in core's plain `modal/1`, which closes in the browser and asks nobody. No page mounted its
  form with `notify_dirty`.
- **Decided:** what opens a form starts it over (`reset: true` where a page sends the record), or the words of a discarded form
  came back.
- **Decided:** a press beside the window asks as well; with nothing typed it closes the window.
- **Decided:** the version history windows stay `modal/1`: nothing is typed there.
- **Decided:** the note's and the comment's window is drawn while `Windows.open?/2` says so; `cancel_note_form`,
  `cancel_comment_form` and the two `show_…_form` assigns are gone.
- **Known limit:** with `mishka_gervaz` 0.0.17 a picture the form refused still counts as chosen until it is taken off.
- **Checks:** `form_windows_test.exs`: each window, a new and a saved record, a link, Back, and an address of another site.
- **Files for agents:** `CHANGELOG.md`, `TODO.md`, `docs/agents/admin-pages.md`, `docs/agents/extension-wiring.md` updated. No
  guess, no ADR.
- **Next:** the line in `TODO.md`, after core's release.
- **Questions for the owner:** none.
