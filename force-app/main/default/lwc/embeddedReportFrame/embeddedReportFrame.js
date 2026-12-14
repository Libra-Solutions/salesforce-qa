import { LightningElement, api, wire } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';

// Matches {{$Record.Field}} or {{$Record.Relationship.Field}}, whitespace-tolerant.
const TOKEN_PATTERN = /\{\{\s*\$Record\.([A-Za-z0-9_.]+)\s*\}\}/g;

const DEFAULT_HEIGHT = 600;

export default class EmbeddedReportFrame extends LightningElement {
    @api recordId;
    @api objectApiName;

    /** URL to embed. May contain {{$Record.FieldApiName}} tokens. */
    @api urlTemplate;
    /** Accessible title for the iframe. */
    @api frameTitle;
    /** Frame height in pixels. */
    @api height;

    record;
    recordError;

    /** Field paths referenced by the template, e.g. ['Name', 'Account.Name']. */
    get fieldPaths() {
        const paths = new Set();
        for (const match of (this.urlTemplate || '').matchAll(TOKEN_PATTERN)) {
            if (match[1] !== 'Id') {
                paths.add(match[1]);
            }
        }
        return [...paths];
    }

    get hasRecordTokens() {
        return new RegExp(TOKEN_PATTERN.source).test(this.urlTemplate || '');
    }

    // optionalFields: a field the user can't see, or a typo, comes back
    // missing instead of failing the whole request.
    get optionalFields() {
        const paths = this.fieldPaths;
        if (!this.objectApiName || paths.length === 0) {
            return undefined; // leaves the wire idle
        }
        return paths.map((path) => `${this.objectApiName}.${path}`);
    }

    @wire(getRecord, { recordId: '$recordId', optionalFields: '$optionalFields' })
    wiredRecord({ data, error }) {
        this.record = data;
        this.recordError = error;
    }

    /** Computes what to render: { url } | { loading } | { message }. */
    get view() {
        const template = (this.urlTemplate || '').trim();
        if (!template) {
            return { message: 'Set a Report URL in the component properties.' };
        }

        if (this.hasRecordTokens && !this.recordId) {
            return { message: '{{$Record...}} tokens only work on a record page.' };
        }
        if (this.recordError) {
            return { message: `Could not load record data: ${reduceError(this.recordError)}` };
        }
        if (this.fieldPaths.length > 0 && !this.record) {
            return { loading: true };
        }

        const missing = [];
        const url = template.replace(TOKEN_PATTERN, (token, path) => {
            const value = this.valueFor(path);
            if (value === undefined) {
                missing.push(path);
                return '';
            }
            // Encode so record data can never change the host or path of the URL.
            return value === null ? '' : encodeURIComponent(String(value));
        });

        if (missing.length > 0) {
            return {
                message: `These fields don't exist on ${this.objectApiName} or you don't have access to them: ${missing.join(', ')}. Field names are case-sensitive API names.`
            };
        }

        let parsed;
        try {
            parsed = new URL(url);
        } catch (e) {
            return { message: 'The Report URL is not a valid URL.' };
        }
        if (parsed.protocol !== 'https:') {
            return { message: 'The Report URL must start with https://.' };
        }

        return { url: parsed.href };
    }

    /**
     * Returns the field value (null when blank), or undefined when the field
     * isn't on the record (bad name or no field-level access).
     */
    valueFor(path) {
        if (path === 'Id') {
            return this.recordId;
        }
        const parts = path.split('.');
        let node = this.record;
        for (let i = 0; i < parts.length; i++) {
            const field = node?.fields?.[parts[i]];
            if (!field) {
                return undefined;
            }
            if (i === parts.length - 1) {
                return field.value;
            }
            node = field.value;
            if (node === null) {
                return null; // empty lookup, e.g. no Account: treat as blank
            }
        }
        return undefined;
    }

    get frameStyle() {
        const height = Number(this.height) > 0 ? Number(this.height) : DEFAULT_HEIGHT;
        return `height: ${height}px;`;
    }

    get title() {
        return this.frameTitle || 'Embedded report';
    }
}

function reduceError(error) {
    if (Array.isArray(error?.body)) {
        return error.body.map((e) => e.message).join(', ');
    }
    return error?.body?.message || error?.message || 'Unknown error';
}