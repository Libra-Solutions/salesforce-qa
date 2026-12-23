# salesforce-qa – Salesforce DX project

Baseline of the QA sandbox (`https://oasiscrm--qa.sandbox.my.salesforce.com/`), retrieved as a full-org snapshot. Repo: `Libra-Solutions/salesforce-qa` (**public**).

## Layout
- Source: `force-app/main/default` (single package directory)
- Manifest: `manifest/package.xml` – generated from the org (`sf project generate manifest --from-org qa`); covers all supported metadata types
- Apex: `classes/`, `triggers/` – keep trigger logic in handler classes
- LWC: `lwc/` – camelCase folder names
- API version: 68.0 (see `sfdx-project.json`)

## Orgs
- `qa` = QA sandbox (the only org for this repo)
- There is no production alias in this workflow. Never deploy to production.

## Commands
- Validate (nothing saved to the org):
  `sf project deploy start --dry-run --source-dir force-app --test-level RunLocalTests --target-org qa`
- Run tests:
  `sf apex run test --test-level RunLocalTests --target-org qa --wait 20 --result-format human`
- Re-sync from the org (full):
  `sf project retrieve start --manifest manifest/package.xml --target-org qa --wait 60`
- Retrieve a subset:
  `sf project retrieve start --source-dir <path> --target-org qa`
- Lint / format: `npm run lint`, `npm run prettier` (run `npm install` once first)

## Rules
- This repo is public: never commit secrets, keys, certificates, tokens, or customer data. `*.crt`, `*.key`, `*.pem`, `*.p12`, `*.jks` are gitignored – keep it that way.
- Review `namedCredentials/`, `authproviders/`, `connectedApps/`, `samlssoconfigs/` and `remoteSiteSettings/` diffs for sensitive values before committing.
- Never run `sf project deploy start` without `--dry-run` unless the user explicitly says so.
- Do not modify profiles or delete metadata without asking first.
- Every Apex class needs a test class with at least 85% coverage and real assertions.
- Bulkify everything: no SOQL or DML inside loops.
- A full retrieve takes ~7 minutes and touches thousands of files; prefer targeted retrieves for day-to-day changes.
- Retrieve warnings about missing sample EmailTemplates, installed packages (`mule`, `sl_flow`) and some standard ListViews are expected.

## Workflow
- Branch from `main`: `feature/<JIRA-KEY>-short-name`. Land changes through PRs.
- Run the validate command before saying a change is done, and report the result.
- Keep PRs small; describe what changed and why.

## Org alias (local machine)
- This repo deploys to the `qa` sf alias = `https://oasiscrm--qa.sandbox.my.salesforce.com` (verified with `sf org display --target-org qa`).
- Always pass `--target-org qa` explicitly; do not rely on the default org.

