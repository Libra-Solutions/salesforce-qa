// @ts-check
import eslint from "@eslint/js";
import tseslint from "typescript-eslint";
import playwright from "eslint-plugin-playwright";

export default tseslint.config(
    // 1. Ignore build, report, and auth artifacts
    {
        ignores: ["node_modules/**", "test-results/**", "playwright-report/**", "blob-report/**", "playwright/.cache/**", "playwright/.auth/**"]
    },

    // 2. Base JS & TypeScript recommended rules
    eslint.configs.recommended,
    ...tseslint.configs.recommended,

    // 3. TypeScript rules across all source and test files
    {
        files: ["**/*.ts"],
        languageOptions: {
            parserOptions: {
                projectService: true,
                tsconfigRootDir: import.meta.dirname
            }
        },
        rules: {
            // Catch unawaited Promises (critical for Playwright async calls)
            "@typescript-eslint/no-floating-promises": "error",
            "@typescript-eslint/await-thenable": "error",
            "@typescript-eslint/no-unused-vars": ["warn", { argsIgnorePattern: "^_" }]
        }
    },

    // 4. Playwright-specific rules for test specs and Page Objects
    {
        ...playwright.configs["flat/recommended"],
        files: ["tests/**/*.ts", "src/**/*.ts"],
        rules: {
            ...playwright.configs["flat/recommended"].rules,
            // Enforce strict async/await hygiene for Salesforce Lightning UI
            "playwright/missing-playwright-await": "error",
            "playwright/no-wait-for-timeout": "error",
            "playwright/no-force-option": "warn",
            "playwright/prefer-web-first-assertions": "error",
            "playwright/no-element-handle": "error",
            "playwright/no-eval": "error"
        }
    }
);
