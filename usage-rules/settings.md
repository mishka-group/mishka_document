# Settings

The documentation has no switch for a whole site but the two every extension gets. Code reads one with `MishkaCmsCore.Settings.get/3`.

| Key | Type | Default | For | What it changes |
|---|---|---|---|---|
| `dashboard.widget.doc-open-issues.count` | integer | 5 | a person | how many rows the card "open issues" of the CMS overview shows them |
| `dashboard.widget.doc-recent.count` | integer | 5 | a person | the same for the documents changed last |
| `dashboard.widget.doc-version-activity.count` | integer | 12 | a person | the same for the activity of the versions |
| `mishka_document.active` | boolean | true | a site | whether the documentation is on for the site; off hides its menu and stops its pages |
| `mishka_document.installed` | string | | a site | the version the site was set up with; written by the installer |

What a document looks like and who may read it are fields of the document, not settings: its accent, its own address, its locks.
