---
name: verify
description: See a change to Mishka Document working as a visitor, a site admin or a master would, in a running CMS. Use it after a change to a page, a component, an action, a permission or a plugin and before saying it works, or when someone asks to run, try, check or show it.
---

# See it work

A green suite says the code does what its tests ask. This says a person can use it. Test data only.

## 1. A CMS with Mishka Document in it

Mishka Document has no app of its own: it runs inside [Mishka CMS](https://github.com/mishka-group/mishka_cms). When a
CMS that loads this checkout is running already, and is yours to use, go to step 2. Otherwise:

1. Link this repo, and each Mishka repo you change, into `mishka_cms/__extensions/`.
2. The host has the lines of Mishka Document already (`docs/agents/extension-wiring.md`, "In the host").
3. In `mishka_cms`, with a database name and a port nobody else uses:

```bash
export DB_NAME=<a name of your own> PORT=<a free port>
mix deps.get && mix assets.setup
mix dev_reset                        # drops and remakes $DB_NAME, never on a database somebody uses
mix copy_js_assets
mix run priv/repo/dev_seeds.exs
mix phx.server
```

4. Open `/admin/dashboard/document` and press the set-up button for a site.

## 2. Sign in

| Who | Where |
|---|---|
| owner of a site | `http://localhost:<port>/auth` |
| somebody with no permission | the site's `/auth` |
| a master | `http://localhost:<port>/auth?master_user=true` |

Their accounts and password are those of the dev seed, `mishka_cms_core/lib/mishka_cms_core/dev/generator.ex`. Write the
password nowhere.

## 3. Use what you changed

- **A document**: create one with a version, write two pages, one filed under the other, approve them, publish the version, and read them on the
  site at `/docs/<document>`; take a page's approval back and see it gone from the contents and the search.
- **A draft**: propose a change of a page on Section drafts, approve it in both reviews, and see the page changed.
- **A clone**: clone a version, change a page of the clone, and see the source unchanged; then detach it.
- **A lock**: give a page a permission, and read the contents as a guest and as somebody who holds it.
- **An address of its own**: give a document one, and see `/docs/<document>` answer no more.
- **A language**: open the document in a second language of the site, right to left too.
- **A component**: open its page on the site and in the page builder, where it draws without a visitor.
- **The event log**: see each of the changes above there, with who made it.
- Do it wrong: an empty form, a bad value, the same link twice, a link changed by hand.
- Do it as a master on All sites and as a site admin, on a phone's width, on a second site.

## 4. One thing that must be refused

| Try | The answer |
|---|---|
| open `/admin/dashboard/document` as somebody with no permission | the page does not open |
| open `/admin/dashboard/document/issues` as somebody who holds only `admin:dashboard:document:workspace` | the page does not open |
| ask for a page of an unpublished version, or a locked page, by its address, as a guest | the page says there is no such page, or asks to sign in; the title is nowhere |
| delete a version that others were cloned from | the confirm names how many go with it and says it cannot be undone |

## 5. Show it

What you did and saw (a picture with its address), what was refused and with what sentence, the errors of the browser
console and server log or that there were none, and what you did not try. A wrong page is a finding even if your change
did not cause it: name it, fix it only when it is part of the task.
