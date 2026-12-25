# Testing

`mix test` (the alias runs `ash.setup` first). The harness is in `test/support/`.

| Module | What it gives |
|---|---|
| `MishkaDocument.DataCase` | the sandbox, and `with_queries/1` for the queries a piece of code makes |
| `MishkaDocument.ConnCase` | `settle/2`, which waits until a page has nothing left to do, `await_event_announcements/0`, and the words on a page (`has_text?/3`, `attribute_text/3`) |
| `MishkaDocument.Test.Factory` | `create_<thing>!` for each record |
| `MishkaDocument.TestRouter`, `MishkaDocument.TestEndpoint` and the JSON:API router beside them | the CMS around the documentation, with its pipelines |
| `MishkaDocument.Test.Plugins.*` | small plugins, one a file, in `test/support/plugins/` |
| `MishkaCmsCore.Test.Boot` | starts the repo, the caches and the plugins once, in `test/test_helper.exs` |

A test tagged `benchmark` runs only when it is asked for.

- Jobs are manual: drain them. No sleeps or retries.
- A tenant change is tested with two sites; a permission change with someone who lacks it.
- A plugin test registers a probe; one left in Mnesia is swept at boot by the test helper.
- CI runs its partitions each on its own database (`MIX_TEST_PARTITION`).
- Nothing outside is called, and no mail is sent.
- A new control has a `data-testid`; the ones that are here are found by their `id`.
- When a page hangs, a job stalls or a test waits on a message that never comes, watch the running node
  before guessing: [insider.md](insider.md), or [recon.md](recon.md) for one question.

## A structure that helps build the feature

A feature comes with the test structure that helps build it (a kit in `lib/`, contract cases per plugin
kind, stand-ins for outside services, and `Igniter.Test` for every mix task), not only tests of its
output.

Tests here are not a check of one output after the fact. Each feature comes with the test structure
that makes it easy to build, change and prove: a test kit, contract cases, stand-ins and fixtures,
as Mishka Pay and Igniter do. This page is why, and the rules.
Mishka Document ships no such kit in `lib/` yet: its harness is in `test/support/`. How a test waits, stays async and is proved is in the
`mishka-code-design` skill, `references/testing.md`.

## Learn from

| Pattern | Where | What to copy |
|---|---|---|
| A test kit shipped in `lib/` for the package and for every project that uses it | `mishka_pay/lib/mishka_pay/test.ex` (`MishkaPay.Test`) | `setup!/0` in `test_helper.exs`; `start_plugin!/1`, `await_plugin!/1` (waits on mishka_installer's message, never sleeps); `put_keys/3`, `stub_http/1` per test process through `$callers`, so tests stay `async: true`; `sweep!/1` to clean what a killed run left |
| A contract case every plugin passes, ours and a project's | `mishka_pay/lib/mishka_pay/provider_case.ex` (`use MishkaPay.ProviderCase, provider: …`) | one `use` line runs the whole contract; each stage adds its operations' contract to the case |
| Stand-ins for outside services | `mishka_pay/lib/mishka_pay/__test/` (`MishkaPay.Test.PayPal`), `mishka_pay/test/support/stripe/stripe_mock.ex` | answer as the real service does, with no keys and no network; live tests run only when their key is set (tags excluded in `test_helper.exs`) |
| Test resources and plugins | `mishka_pay/test/support/` (`ash/`, `providers/`, `listeners/`, `gates/`, `credentials/`) | small real Ash resources and plugins made for tests, a `DataCase` with the SQL sandbox |
| Testing a mix task or installer | `mishka_pay/test/mix/tasks/mishka_pay.install_test.exs`, Igniter's `Igniter.Test` (https://igniter.hexdocs.pm/Igniter.Test.html) | `phx_test_project()` / `test_project()`, `assert_creates/2`, `assert_has_patch/3`, `assert_unchanged/1`; run twice, assert nothing changes; all `async: true`, no files written |

## Learn how Igniter built its own test framework, and build ours the same way

Igniter did not test its tasks by their output files. It made a test framework for itself,
`Igniter.Test` (source: `deps/igniter/lib/igniter/test.ex`, docs:
https://igniter.hexdocs.pm/Igniter.Test.html), and every Igniter task is tested with it. Read the
source before writing our kit. What it does, and what ours copies:

| Igniter.Test | What it gives | The shape for ours |
|---|---|---|
| `test_project(files: …)`, `phx_test_project()` | a whole project in memory, nothing on disk, `async: true` | one call that makes a site, its actors, its plugins and a few rows in the sandbox |
| every assertion takes the igniter and returns it | tests read as one pipe | create, publish, sync, assert each, in one pipe |
| `assert_creates`, `assert_has_patch`, `assert_moves`, `assert_rms`, `refute_creates`, `assert_unchanged` | assert on the effect, as a diff, not on the whole output | assert on rows, mail, jobs and events, not on a whole struct |
| `assert_has_notice`, `assert_has_warning`, `assert_has_issue`, `assert_has_task` | what the task told the user and queued | what the site was told, what was refused and why, which job was queued |
| `apply_igniter/1` | carry the result into the next step of the test | go on from the rows, as after a restart |
| `diff/1`, `puts_diff/1` | show what changed when a test fails | the story of a record as text, line by line |
| run twice, `assert_unchanged` | proves the task is idempotent | the same webhook twice makes one change |

Names to start from, as mishka_automation planned them; the shape is the rule: an
in-memory world, pipeable assertions on effects, a text view for failures.

```elixir
test_world(sites: [:one], plugins: [MyPlugin])
|> run!(record)
|> assert_step(:fetch, :ok)
|> assert_notified(:owner)
|> assert_refused("reason")
|> assert_enqueued(:send)
```

`continue!/1` goes on from the rows, as after a restart, and `puts_journal/1` prints the record as text, step by step.

## The structure

```
test/mishka_document/               one file per module or behaviour, the same paths as lib/
test/mishka_document/agent/         the actions an agent may call, and their receipts
test/mishka_document/plugins/       the plugins
test/mishka_document_web/api/json/  the JSON:API, one file a resource
test/mishka_document_web/live/      the admin pages
test/support/                       the test host, the cases and the factory
test/support/plugins/               MishkaDocument.Test.Plugins.*: test plugins, swept at boot
lib/mishka_document/dev/generator.ex   MishkaDocument.Dev.Generator (Ash.Generator), one generator a resource
```

A test plugin is named `MishkaDocument.Test.Plugins.<Name>` in its own file, so `test_helper.exs` sweeps the ones a killed run left
registered. Rows a test starts from come from the factory; a test whose subject is the action itself (its policy, its
validation) calls the action as the person it is about.

A project that writes a plugin boots the CMS in its own `test/test_helper.exs` as this suite does, with this package's
plugins and the prefix of its own test plugins, so a run killed part-way leaves none registered:

```elixir
:ok =
  MishkaCmsCore.Test.Boot.start!(
    otp_app: :my_extension,
    repo: MyExtension.Repo,
    endpoint: MyExtension.TestEndpoint,
    plugins: MishkaCmsCore.Application.plugins() ++ MishkaDocument.Application.plugins(),
    sweep: ["Elixir.MyExtension.Test.Plugins."]
  )

ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(MyExtension.Repo, :manual)
```

## Rules

1. A feature lands with its test kit functions, contract case and stand-ins, not only its tests;
   the kit follows `Igniter.Test`'s shape (in-memory world, pipeable assertions on effects).
2. Wait on messages and telemetry (`assert_receive`), never `Process.sleep`, retries or a longer
   timeout.
3. `async: true` by default. A test is `async: false` only when it changes something every test sees
   (what it changes), and the reason is written at the top of the module.
4. No network: Mishka Document calls nothing outside. A first outside call comes with its `Req.Test` stub or a stand-in.
5. Every mix task and installer is tested with `Igniter.Test`, including that a second run changes
   nothing.
6. The suite's setup (registry, repo, Oban, sweep) runs once in `test_helper.exs`, not per test.

7. A rule that must not touch the database proves it with `with_queries/1`, which answers what the code returned and the queries it
   made. How many rows came back is another question: a page that reads every row of a month into memory
   passes a query count, so a read that adds up has a bound on its rows too.
8. A row made with an actor is made as that person makes it, their permissions checked.
9. A new resource with a site joins `test/mishka_document/site_references_test.exs`, which names another site's record in every field that takes
   one, from its first commit.
10. Waiting for a page: a press or a filter answers before the table's own load does, so `settle/2` of `ConnCase` waits until
    the page has no message and no async left, and answers the page. Never count renders. It waits for every page the test
    opened, as they share one database connection, and a read stopped inside a query ends that connection
    (`DBConnection.OwnershipError`).

## Which libraries are under test

CI tests against the **released** Mishka packages, a clone with siblings against the **unreleased** ones in the folders beside
it, so a green clone does not prove CI. What only a newer library has is asked for in one function, in the code and in the
test. A page offers nothing the library does not have.

## Speed

A site with a person in it costs some 18 ms and 28 queries, and the first use of an event in a run compiles it once, some 40 ms
(mishka_commerce). A test asks for the sites it needs and no more.

A slow test is a bug. Every task checks and fixes it:

- Run `mix test --slowest 10` on what the change touched; put the slowest list in the task report.
- A test over about 1 second, or a suite that got slower, is investigated before the commit: why
  (`async: false` without need, a sleep, a real HTTP call, a plugin started per test, a database
  set up per test, a large fixture, a compile in the test) and refactored to be fast.
- What made it slow, if it can come back, becomes a `FRICTION.md` row and then a check.
