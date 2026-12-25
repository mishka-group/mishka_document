# Words a person reads

The extension brings English alone and the site translates it. The rule itself is at the end of this page.

- A module that shows text: `use Gettext, backend: MishkaCmsCore.Gettext`, then `gettext/1,2`
  and `dgettext/2` (a domain only when the core has it).
- How a message is written (MessageFormat 2, plural forms, isolates), in which language a task or a job speaks, and how a number,
  a date or a list is formatted: the `mishka-localize-image` skill, `references/languages.md`. Here a text that leaves the page is
  the API's answer, a kept log line, a mail, a CSV cell or a name, and a test compares
  through a helper that takes the isolation marks off. A sandbox or a task starts with no language, so a test sets the one it
  needs.
- A message that counts takes the count as a number and never as `Localized.number/1`, and names what it counts with plural forms. Names with "4 more" behind them are `Bidi.named/2`.
- A task of a page is started with `MishkaGervaz.Messages.start_async/4`, or its words are English.
- A list is `Localized.list/2`, `Bidi.listed/1` or `Languages.names/1`, never `Enum.join/2` with a comma.
- **What the pages of the site say to a visitor from code** is a runtime word: name its key in one list and on the event
  `runtime:translations:used_keys`, or "Remove unused" deletes it (`lib/mishka_document/plugins/used_translation_keys.ex`).
- A text that is kept in the site from then on, as the first wording of a page, is `gettext_noop/1`
  said with `Localized.plain/3` inside `Languages.speaking/2`. The page that offers it says when it is still in English.
- Texts people typed that are joined on one line (an address, the parts of a name) go through
  a bidi helper, so an Arabic part does not turn its neighbours round.
- A permission name is written whole (`~w(admin:dashboard:document admin:api:document)`),
  never glued from pieces; a prefix is `{:under, prefix}`.
- Text declared at compile time (sidebar items, the installer's `extra`,
  settings): `gettext_noop/1`, translated where it is drawn.
- The domain and every resource with gervaz tables or forms:
  `use MishkaGervaz.Messages, backend: MishkaCmsCore.Gettext`.
- A refusal or an error a person reads is a translated sentence (`MishkaGervaz.Errors.translate_error/2`
  for Ash errors), never `inspect/1` or an exception's text.
- Never a literal string in a template, a flash or a notice.
- **English alone.** No text in another language, and no map of texts by language, stands in `lib` or `priv`.
  The site translates: runtime words on the CMS page Translations,
  gettext in its own catalogue, where `mix mishka_cms_core.gettext.collect`, run in the site, gathers the messages of every package it
  installed.
- A test that needs a translated word writes it itself. A gettext message with no translation begins with `[es] ` in a test.

## The rule

Hard rule 18 in full. **Every word a person reads goes through gettext, the CMS's way**: the backend is the core's,
`MishkaCmsCore.Gettext`; this repo has no backend and no gettext catalogue of its own. No literal string in a
template, a flash or a notice, and never `inspect/1` or an exception's text for a refusal: it is a translated
sentence. Messages are MessageFormat 2; text that is stored or leaves a page is
`MishkaCmsCore.Localized.plain/3`; a permission name is written whole. **An extension brings
English alone**: no text in another language in `lib` or `priv`.
The site translates it: a visitor's words on the CMS page Translations, the rest in its own catalogue, gathered by
`mix mishka_cms_core.gettext.collect`.

Words of the documentation that need care:

- A person reads **document** and **page**; code, permissions and the API say `workspace` and `section` ([GLOSSARY.md](../../GLOSSARY.md)).
- The bar under the header is written by a plugin: its words are `MishkaDocument.Plugins.PageFrame.words/0`, registered in the site by
  `MishkaDocument.Provision` and named by `MishkaDocument.Plugins.UsedTranslationKeys`.
- `{{doc.version}}` in a page's text is filled with the version the reader is on: leave it as it is in a translation.
