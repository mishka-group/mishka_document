<!--
SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>

SPDX-License-Identifier: Apache-2.0
-->

# A version's Clone opens the version form

- **Done:** the row's Clone sends the version form `source_version_id` and the status Draft as defaults and opens its window
  (`WorkspaceVersion.Index`, `open_form/2`). The small window with its own form and its events are gone.
- **Why:** that window was a second form for what "Clone from" of the version form already does, written by hand (hard rule 6), and
  it closed with what was typed and asked nothing.
- **Decided:** the page opens Add Version too (`add_version`), as the form keeps the defaults it was last given: opened in the
  browser alone it would still name the version of the last Clone.
- **Changed for the reader:** a clone's status, latest mark and date can be set at once; before it was always a draft. The save
  runs in the page as every save of this form does, and not beside it.
- **Checks:** `workspace_version_clone_test.exs`, `form_windows_test.exs`. Not opened in a browser.
- **Files for agents:** `CHANGELOG.md`, `TODO.md` updated. No guess, no ADR.
- **Next:** nothing of this piece.
- **Questions for the owner:** none.
