## Ticket

<!-- Link(s) to the ticket(s) this PR covers. Write "N/A" for pure tooling/docs changes. -->

## Summary

<!-- 1-3 sentences: what this PR adds or changes, and why. -->

## Type of change

<!-- Keep the ones that apply, delete the rest. -->

- [ ] New tests
- [ ] Update to existing tests
- [ ] Page object / helper / field-mapping change
- [ ] Config, CI or tooling
- [ ] Docs (`CLAUDE.md`, `README.md`)

## Scope

<!-- Tick everything this PR touches. -->

- **App:** [ ] Sales (Firm Sales) &nbsp; [ ] Provider Sales
- **System compared against Salesforce:** [ ] C3 &nbsp; [ ] CashTrax &nbsp; [ ] None (Salesforce UI only)
- **Sync direction tested:** [ ] Salesforce → C3/CashTrax &nbsp; [ ] C3/CashTrax → Salesforce &nbsp; [ ] N/A
- **Objects:** <!-- e.g. Lead, Contact, Opportunity, custom objects -->

## Environment tested against

<!-- Name the real hosts, not just "qa", e.g. Salesforce `oasiscrm--qa.sandbox.my.salesforce.com`, C3 QA <host>, CashTrax QA <host>. QA sandboxes only; never production. -->

## Test results

<!-- Command run and result, as of the last run before requesting review, e.g.
`npx playwright test --grep "@sync"`: 12 passed, 0 failed, 1 skipped.
State how many times you ran it and whether it was stable (flaky tests need a note). -->

## Coverage

<!-- Bullet list of what is tested. Map each bullet to an acceptance criterion in the ticket where there is one, so a reviewer can check the PR against the ticket without re-deriving it. -->

## Field mapping validated

<!-- Only for sync tests. List each compared field and its source → target mapping, e.g.
| Salesforce field | C3 field | CashTrax field | Notes |
|---|---|---|---|
| `Lead.Email` | `<field>` | `<field>` | exact match |
Note any transformation (formatting, picklist translation) and the max sync wait used in polling. Delete if not applicable. -->

## Test data and cleanup

<!-- How records are created (unique run-id suffix), found in each system, and cleaned up. Note anything left behind in a shared sandbox, and any test tagged `@destructive`. -->

## Infrastructure

<!-- Only if this PR adds or changes a helper, auth flow, page object, Playwright config or workflow. Delete if there is nothing here. -->

## Known gaps (not covered)

<!-- Anything the ticket asks for that this PR does NOT verify, and why (blocked by another ticket, no API access, out of scope). Name gaps here so they aren't mistaken for full coverage. Write "None" if there are none. -->

## Heads up

<!-- Anything a reviewer or CI needs to know that isn't obvious from the diff: a secret to add in GitHub or `.env`, a dependency on another PR, a live environment problem found while testing. Delete if not applicable. -->

## Checklist

- [ ] Branched from a freshly fetched `origin/main`; not pushing to `main` directly
- [ ] `npm run typecheck` and `npm run lint` pass
- [ ] `npx prettier --check .` passes
- [ ] No credentials, tokens, record IDs or customer data committed (`.env`, `playwright/.auth/` and reports stay untracked)
- [ ] Tests are independent and parallel-safe, with unique test data
- [ ] Sync waits use `expect.poll` / `toPass` with a documented timeout, not fixed sleeps
- [ ] Assertions compare mapped fields explicitly, not whole objects
- [ ] Tests are tagged (`@sales`, `@provider-sales`, `@sync`, `@smoke`, `@destructive`, `@fixme` as applicable)
- [ ] `CLAUDE.md` updated if structure, commands or conventions changed
