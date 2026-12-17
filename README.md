## Playwright automation testing repo

This project is the automated testing repository for Salesforce QA using Playwright.

Reference Confluence automation testing information: https://keyjira.atlassian.net/wiki/spaces/MOV/pages/2095317031/Automated+Testing

This project includes UI tests for SalesForce Sales and ProviderSales.

## Quick start (existing clone)

If you have cloned this repo, `package.json` already lists everything, so you only need:

```bash
npm install
npx playwright install chromium
```

Then create a `.env` in the repo root (it is gitignored, never commit it):

```
SF_BASE_URL=https://oasiscrm--qa.sandbox.my.salesforce.com/
SF_USERNAME=<qa user>
SF_PASSWORD=<qa password>
```

Run against the QA sandbox only: `npx playwright test`. Checks: `npm run typecheck`, `npm run lint`, `npx prettier --check .`. See `CLAUDE.md` for tags and conventions.

## Setting up your development environment (from scratch)

1. Install Node.js Package Manager: https://nodejs.org/en/download
2. Install VS Code: https://code.visualstudio.com/Download
3. Clone the test-automation repo to your local machine
4. Using the terminal/console, navigate to the project directory (salesforce-qa) before running any of the commands below.
5. Initialize Node.js using `npm init -y`. This creates the `package.json` file that tracks the project's dependencies and scripts.
6. Create a `.gitignore` file in the project root. It keeps secrets (`.env`, saved auth state) and generated artifacts (`node_modules`, test reports) out of Git.
7. Install the Playwright test runner and TypeScript support using `npm install -D @playwright/test typescript @types/node`. `@playwright/test` runs the tests, `typescript` lets us write them in TypeScript, and `@types/node` provides type definitions for Node.js APIs.
8. Download the required browser binaries (Chromium only, which is enough for Salesforce Lightning) using `npx playwright install chromium`. Playwright drives its own browser builds, so tests can't run without them.
9. Install dotenv using `npm install dotenv`. It loads environment variables (URLs, usernames, passwords) from a local `.env` file so credentials are never hard-coded in tests.
10. Install a compatible TypeScript version using `npm install -D typescript@^5.8.0`. This pins TypeScript to a version supported by the lint tooling below.
11. Generate the TypeScript configuration using `npx tsc --init`. This creates `tsconfig.json`, which controls how the `.ts` test files are compiled and type-checked.
12. Install ESLint and Prettier using `npm install -D eslint typescript-eslint eslint-plugin-playwright prettier`. ESLint (with the TypeScript and Playwright plugins) catches code problems and bad test patterns, and Prettier keeps formatting consistent.
13. Install the ESLint core rules using `npm install -D @eslint/js`. It provides the recommended base rule set used in `eslint.config.mjs`.
14. Pin the exact Prettier version using `npm install --save-dev --save-exact prettier`. An exact version makes sure everyone on the team formats code identically.
15. Install the Playwright HTML Report plugin using `npm i -D playwright-html`. It produces a readable HTML report of test results.
16. Install the Excel library using `npm install xlsx`. It reads and writes `.xlsx` files, which are used for test data and for comparing data between Salesforce, C3 and CashTrax.
17. Install Claude Code (optional, Windows PowerShell). It is an AI assistant that works in the terminal and uses the project's `CLAUDE.md`.
    1. Install it: `irm https://claude.ai/install.ps1 | iex`
    2. Add it to your user PATH so the `claude` command can be found:
        ```powershell
        $currentPath = [Environment]::GetEnvironmentVariable('PATH', 'User')
        [Environment]::SetEnvironmentVariable('PATH', "$currentPath;$env:USERPROFILE\.local\bin", 'User')
        ```
    3. Close PowerShell completely and open a new window so Windows loads the updated PATH.
    4. Navigate back to the project folder and run `claude`. On first launch it walks you through browser login.

## GitHub repository

This repository is hosted on GitHub: https://github.com/Libra-Solutions/salesforce-qa

### Clone the repository

```bash
git clone https://github.com/Libra-Solutions/salesforce-qa.git
cd salesforce-qa
```

### Connect an existing local project to the GitHub repo

```bash
git remote add origin https://github.com/Libra-Solutions/salesforce-qa.git
git remote -v
git push -u origin main
```

### Everyday workflow

```bash
git checkout -b feature/my-change   # create a branch
git add .
git commit -m "Describe your change"
git push -u origin feature/my-change
```

Then open a Pull Request on GitHub targeting `main`.

## Using testData.json with env.json utility functions - writeTestDataValue and getTestDataValue

What is testData.json?

testData.json is a simple JSON file used to persist data between test runs.The file is located in the utils folder

example structure - you can keep adding your values
{
"appointmentRequestId": null
}

1. Writing data

Use writeTestDataValue to save or update a key-value pair in testData.json:

import { writeTestDataValue } from "../../utils/utils"

example-
writeTestDataValue("appointmentRequestId", 241085);

2. Reading data

Use getTestDataValue to read a value from testData.json:

import { getTestDataValue } from "../../utils/utils";

example-
const appointmentRequestId = getTestDataValue("appointmentRequestId");
console.log("Loaded appointmentRequestId:", appointmentRequestId);
