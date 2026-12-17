# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Playwright end-to-end test project (`salesforce-qa`, CommonJS, TypeScript). Repo: `Libra-Solutions/salesforce-qa`.

**Purpose:** automate the Salesforce **Sales** (Firm Sales) and **Provider Sales** apps in the QA sandbox (`https://oasiscrm--qa.sandbox.my.salesforce.com/`) and validate that the data stays in sync for following two systems:

- **C3**
- **CashTrax**

Salesforce is the system under test; C3 and CashTrax are what its data is compared against.

## Test scope

1. **Salesforce UI flows** in both apps: create/edit/convert Accounts, Leads, Contacts, Opportunities and related records in Sales and in Provider Sales.
2. **Sync validation:** after a Salesforce action, find the same record in C3 and in CashTrax and assert the mapped fields match (names, contact details, status/stage, amounts, IDs). Compare field by field using explicit mappings, not whole-object equality.
3. **Direction:** confirm with the user whether only Salesforce to C3/CashTrax is in scope, or also updates flowing back.

Open items to confirm before writing tests (don't guess): how C3 and CashTrax are accessed (UI), their QA URLs and auth method, the field mapping between systems, and expected sync latency.

## Intended structure

- `tests/sales/`, `tests/provider-sales/`: Salesforce specs per app
- `tests/sync/`: cross-system comparison specs (Salesforce vs C3 vs CashTrax)
- `tests/pages/`: page objects per system
- `tests/utils/`: auth helpers, test data helpers, field-mapping definitions
- Separate Playwright projects for `sales` and `provider-sales` (different users and auth states). Chromium is enough for Salesforce Lightning.

## Testing guidance

- Sync is asynchronous: poll with `expect.poll` / `expect(...).toPass({ timeout })` instead of fixed sleeps, with a documented max wait.
- Create unique, traceable test data (e.g. a run-id suffix in names) so each record can be found in all three systems and cleaned up.
- Prefer API reads (Salesforce REST/SOQL) for Salesforce-side data when available. C3 and CashTrax are accessed through their UI only, so read them with page objects; use the Salesforce UI only for the flows under test.
- In Lightning use `getByRole`/`getByLabel` and wait for the page to settle rather than using timeouts.
- Tests must be independent and parallel-safe; avoid shared mutable records. Data that must persist between runs goes through a helper in `tests/utils/` (gitignored `testData.json`).
- Run only against QA sandboxes. Never point tests at production Salesforce, C3 or CashTrax.

## Non-negotiable rules

- **Never hardcode credentials, tokens, URLs or record IDs.** Read secrets from `.env` via `dotenv`, and create or query record IDs at runtime. No real customer data in tests; the repo is public.
- **Check for an existing spec, page object or helper before creating a new one.**
- **Don't assume a field, picklist value or payload shape; verify it live.** Salesforce API names and picklist values can differ from UI labels, and C3/CashTrax shapes are unconfirmed. If an assertion fails on shape, log the actual response once instead of guessing.
- **Cache auth, don't log in per test.** Use Playwright `storageState` under the gitignored `playwright/.auth/`, one state per app/user.
- **One shared API helper; no `response.ok()` next to an exact status assertion.** It breaks negative tests that expect 4xx/5xx.
- **Every change reaches `main` through a pull request.** Never push to `main` directly.
- **Start every new branch from a freshly fetched `origin/main`:** `git fetch origin && git switch -c <type>/<slug> origin/main`.
- **PR descriptions follow the sections in `pull_request_template.md`**, not a freeform summary.
- **Tags:** `@sales`, `@provider-sales`, `@sync`, `@smoke` (core positive paths only), `@destructive` (mutates shared state), and `@fixme` (known real bug, with the ticket in a comment).

## Running tests locally

Tests run against the Salesforce QA sandbox (`https://oasiscrm--qa.sandbox.my.salesforce.com/`). There is no `ENV` switch: the target comes from `SF_BASE_URL` in the gitignored `.env`, which must point at QA.

1. First-time setup: `npm install`, then `npx playwright install chromium`.
2. Create `.env` in the repo root (never commit it):

```
SF_BASE_URL=https://oasiscrm--qa.sandbox.my.salesforce.com/
SF_USERNAME=<qa user>
SF_PASSWORD=<qa password>
```

3. Run the tests (chromium only):

```
npx playwright test --project=chromium                        # all tests
npx playwright test --project=chromium --grep "@sales"        # Sales (Firm Sales) app
npx playwright test --project=chromium --grep "@provider-sales"  # Provider Sales app
npx playwright test --project=chromium --grep "@sync"         # Salesforce vs C3/CashTrax sync
npx playwright test --project=chromium --headed               # watch the browser
npx playwright show-report                                    # open the HTML report
```

Note: `playwright.config.ts` loads `.env` via `dotenv`, sets `baseURL` from `SF_BASE_URL`, and defines the `chromium` project only (firefox and webkit are commented out). The `sales` / `provider-sales` projects don't exist yet, so use `--grep` to pick an app. `--project=chromium` is optional while chromium is the only project.

## Commands

- Install: `npm install`
- Run tests: `npm test` (runs `playwright test`) or `npx playwright test`
- Single file / test: `npx playwright test path/to/file.spec.ts` or `npx playwright test -g "test title"`
- By tag: `npx playwright test --grep "@sync"`
- Headed / debug: `npx playwright test --headed` / `npx playwright test --debug`
- Typecheck: `npm run typecheck`
- Lint: `npm run lint` / `npm run lint:fix` (flat config `eslint.config.mjs`: typescript-eslint + eslint-plugin-playwright)
- Format: `npx prettier --check .` (`.prettierrc`: 4-space indent, semicolons, no trailing commas, `printWidth` 300)

## CI

`.github/workflows/playwright.yml`:

- Pull requests to `main` run typecheck, lint and `prettier --check` only. No secrets are used.
- Playwright tests run only through a manual `workflow_dispatch` run (optional `grep` input), chromium only. It needs the repo secrets `SF_BASE_URL`, `SF_USERNAME` and `SF_PASSWORD`, and refuses to run unless `SF_BASE_URL` contains `.sandbox.my.salesforce.com`.

## Files that must never be committed

Currently ignored in `.gitignore`:

- `node_modules/`
- `.env` (Salesforce credentials, loaded via `dotenv`)
- Playwright output: `/test-results/`, `/playwright-report/`, `/blob-report/`, `/playwright/.cache/`
- Logs and OS files: `*.log`, `.DS_Store`, `Thumbs.db`
- Saved auth state: `/playwright/.auth/` (see Non-negotiable rules)
- Persisted test data: `testData.json` (see Testing guidance)
- Local Claude settings: `.claude/settings.local.json`

Add any new secret, generated or local-only file to `.gitignore` when it is first created.

Check `git status` before every commit.
