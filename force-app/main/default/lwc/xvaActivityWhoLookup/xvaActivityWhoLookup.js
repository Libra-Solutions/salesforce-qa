import { LightningElement, api } from 'lwc';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import search from '@salesforce/apex/XVA_ActivityWhoLookupController.search';
import getRelatedContext from '@salesforce/apex/XVA_ActivityWhoLookupController.getRelatedContext';
import getRecordsByIds from '@salesforce/apex/XVA_ActivityWhoLookupController.getRecordsByIds';

const SCOPE_RELATED = 'Related';
const SCOPE_ALL = 'All';
const MIN_SEARCH_LENGTH = 2;
const SEARCH_DELAY = 300;
const OBJECTS = {
    Contact: { label: 'Contacts', singular: 'contact', iconName: 'standard:contact' },
    Lead: { label: 'Leads', singular: 'lead', iconName: 'standard:lead' },
    User: { label: 'People', singular: 'user', iconName: 'standard:user' }
};
const OPTION_CLASS = 'slds-media slds-listbox__option slds-listbox__option_entity slds-listbox__option_has-meta';
const LEAD_WITH_WHAT_ERROR =
    'A lead can\'t be added to an activity that\'s related to an account or opportunity. Choose a contact instead.';

/**
 * Flow screen lookup that mimics the activity Name (WhoId) lookup.
 *
 * Who rules apply unless Allow Mixed Objects is true: the user can pick several contacts
 * or a single lead, and a lead can't be combined with a Related To (WhatId) record.
 */
export default class XvaActivityWhoLookup extends LightningElement {
    @api label = 'Name';
    @api whatId;
    @api allowedObjects = 'Contact,Lead';
    @api defaultObject;
    @api multiSelect = false;
    @api allowMixedObjects = false;
    @api hideScopeToggle = false;
    @api required = false;
    @api maxSelections = 50;
    @api placeholder;

    @api
    get selectedId() {
        if (!this.initialized) {
            return this._selectedIdInput;
        }
        return this.selections.length ? this.selections[0].id : null;
    }
    set selectedId(value) {
        this._selectedIdInput = value;
    }

    @api
    get selectedIds() {
        if (!this.initialized) {
            return this._selectedIdsInput;
        }
        return this.selections.map((selection) => selection.id);
    }
    set selectedIds(value) {
        this._selectedIdsInput = value;
    }

    @api
    get selectedObjectType() {
        return this.selections.length ? this.selections[0].objectType : null;
    }
    set selectedObjectType(value) {
        // Output only; the object type comes from the selected records.
    }

    selections = [];
    currentObject;
    scope = SCOPE_ALL;
    relatedContext;
    searchTerm = '';
    results = [];
    hasSearched = false;
    isLoading = false;
    isOpen = false;
    objectMenuOpen = false;
    highlightIndex = -1;
    errorMessage;
    initialized = false;

    _selectedIdInput;
    _selectedIdsInput;
    _searchTimeout;
    _searchSequence = 0;

    async connectedCallback() {
        this.currentObject = this.resolveDefaultObject();
        await Promise.all([this.loadRelatedContext(), this.loadInitialSelections()]);
        this.scope = this.defaultScopeFor(this.currentObject);
        this.initialized = true;
    }

    disconnectedCallback() {
        clearTimeout(this._searchTimeout);
    }

    @api
    validate() {
        if (this.required && this.selections.length === 0) {
            return { isValid: false, errorMessage: `Complete the ${this.label} field.` };
        }
        if (!this.allowMixedObjects && this.whatId && this.selections.some((s) => s.objectType === 'Lead')) {
            return { isValid: false, errorMessage: LEAD_WITH_WHAT_ERROR };
        }
        return { isValid: true };
    }

    // ----- Setup -----

    get allowedObjectList() {
        const list = (this.allowedObjects || '')
            .split(',')
            .map((value) => value.trim())
            .filter((value) => OBJECTS[value]);
        return list.length ? list : ['Contact'];
    }

    resolveDefaultObject() {
        const allowed = this.allowedObjectList;
        return allowed.includes(this.defaultObject) ? this.defaultObject : allowed[0];
    }

    async loadRelatedContext() {
        if (!this.allowedObjectList.includes('Contact') || this.hideScopeToggle) {
            return;
        }
        try {
            this.relatedContext = await getRelatedContext({ whatId: this.whatId || null });
        } catch (error) {
            this.relatedContext = { relatedAvailable: false, reason: this.reduceError(error) };
        }
    }

    async loadInitialSelections() {
        let ids = Array.isArray(this._selectedIdsInput) ? this._selectedIdsInput.filter(Boolean) : [];
        if (!ids.length && this._selectedIdInput) {
            ids = [this._selectedIdInput];
        }
        if (!this.multiSelect) {
            ids = ids.slice(0, 1);
        }
        if (!ids.length) {
            return;
        }
        try {
            const records = await getRecordsByIds({ recordIds: ids });
            this.selections = records.filter((record) => this.allowedObjectList.includes(record.objectType));
            if (this.selections.length) {
                this.currentObject = this.selections[0].objectType;
            }
        } catch (error) {
            this.errorMessage = this.reduceError(error);
        }
    }

    defaultScopeFor(objectName) {
        return objectName === 'Contact' && this.relatedAvailable ? SCOPE_RELATED : SCOPE_ALL;
    }

    // ----- Scope toggle -----

    get showScopeToggle() {
        return !this.hideScopeToggle && this.allowedObjectList.includes('Contact');
    }

    get relatedAvailable() {
        return Boolean(this.relatedContext && this.relatedContext.relatedAvailable);
    }

    get relatedDisabled() {
        return this.currentObject !== 'Contact' || !this.relatedAvailable;
    }

    get relatedDisabledReason() {
        if (!this.showScopeToggle || !this.relatedDisabled) {
            return null;
        }
        if (this.currentObject !== 'Contact') {
            return `Related isn't available for ${OBJECTS[this.currentObject].label.toLowerCase()}.`;
        }
        return this.relatedContext ? this.relatedContext.reason : null;
    }

    get relatedVariant() {
        return this.scope === SCOPE_RELATED ? 'brand' : 'neutral';
    }

    get allVariant() {
        return this.scope === SCOPE_ALL ? 'brand' : 'neutral';
    }

    handleScopeClick(event) {
        const scope = event.currentTarget.dataset.scope;
        if (scope === this.scope) {
            return;
        }
        this.scope = scope;
        this.resetResults();
        const input = this.template.querySelector('input.xva-search-input');
        if (input) {
            input.focus();
        }
        if (this.scope === SCOPE_RELATED || this.searchTerm.length >= MIN_SEARCH_LENGTH) {
            this.isOpen = true;
            this.runSearch();
        }
    }

    // ----- Object switcher -----

    get showObjectSwitcher() {
        return this.allowedObjectList.length > 1;
    }

    get currentIconName() {
        return OBJECTS[this.currentObject].iconName;
    }

    get objectSwitcherTitle() {
        return `Search ${OBJECTS[this.currentObject].label}`;
    }

    get objectMenuClass() {
        return `slds-dropdown-trigger slds-dropdown-trigger_click${this.objectMenuOpen ? ' slds-is-open' : ''}`;
    }

    get objectOptions() {
        return this.allowedObjectList.map((value) => {
            const disabled = this.isObjectLocked(value);
            const selected = value === this.currentObject;
            let className = 'slds-media slds-listbox__option slds-listbox__option_plain slds-media_small';
            if (selected) {
                className += ' slds-is-selected';
            }
            if (disabled) {
                className += ' xva-option-disabled';
            }
            const lockedType = this.selections.length ? this.selections[0].objectType : null;
            return {
                value,
                label: OBJECTS[value].label,
                iconName: OBJECTS[value].iconName,
                selected,
                disabled,
                className,
                title: disabled
                    ? `Remove the selected ${OBJECTS[lockedType].label.toLowerCase()} to search ${OBJECTS[value].label.toLowerCase()}.`
                    : OBJECTS[value].label
            };
        });
    }

    // In multi-select who mode, contacts and a lead can't be mixed.
    isObjectLocked(objectName) {
        return (
            this.multiSelect &&
            !this.allowMixedObjects &&
            this.selections.length > 0 &&
            this.selections[0].objectType !== objectName
        );
    }

    toggleObjectMenu() {
        this.objectMenuOpen = !this.objectMenuOpen;
        this.isOpen = false;
    }

    handleObjectSelect(event) {
        const value = event.currentTarget.dataset.value;
        if (this.isObjectLocked(value)) {
            return;
        }
        this.objectMenuOpen = false;
        if (value !== this.currentObject) {
            this.currentObject = value;
            this.scope = this.defaultScopeFor(value);
            this.searchTerm = '';
            this.resetResults();
        }
        const input = this.template.querySelector('input.xva-search-input');
        if (input) {
            input.focus();
        }
    }

    // ----- Search -----

    get effectiveMax() {
        if (!this.multiSelect) {
            return 1;
        }
        if (!this.allowMixedObjects && this.selections.length && this.selections[0].objectType === 'Lead') {
            return 1;
        }
        return this.maxSelections || 50;
    }

    get singleSelection() {
        return !this.multiSelect && this.selections.length ? this.selections[0] : null;
    }

    get showSearchInput() {
        return !this.singleSelection && this.selections.length < this.effectiveMax;
    }

    get showPills() {
        return this.multiSelect && this.selections.length > 0;
    }

    get inputPlaceholder() {
        return this.placeholder || `Search ${OBJECTS[this.currentObject].label}...`;
    }

    get comboboxClass() {
        return `slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click${this.isOpen ? ' slds-is-open' : ''}`;
    }

    get formElementClass() {
        return `slds-form-element${this.errorMessage ? ' slds-has-error' : ''}`;
    }

    get displayResults() {
        return this.availableResults.map((result, index) => ({
            ...result,
            highlighted: index === this.highlightIndex,
            className: index === this.highlightIndex ? `${OPTION_CLASS} slds-has-focus` : OPTION_CLASS
        }));
    }

    get availableResults() {
        const selectedIds = new Set(this.selections.map((selection) => selection.id));
        return this.results.filter((result) => !selectedIds.has(result.id));
    }

    get hasResults() {
        return this.availableResults.length > 0;
    }

    get dropdownMessage() {
        const term = this.searchTerm.trim();
        if (this.scope === SCOPE_RELATED) {
            if (!this.hasSearched) {
                return 'Loading related contacts...';
            }
            return term ? `No related contacts match "${term}".` : 'No related contacts found.';
        }
        if (term.length < MIN_SEARCH_LENGTH) {
            return `Type at least ${MIN_SEARCH_LENGTH} characters to search ${OBJECTS[this.currentObject].label.toLowerCase()}.`;
        }
        return this.hasSearched ? `No results for "${term}".` : 'Searching...';
    }

    handleInputFocus() {
        this.objectMenuOpen = false;
        this.isOpen = true;
        if (this.scope === SCOPE_RELATED && !this.hasSearched) {
            this.runSearch();
        }
    }

    handleInput(event) {
        this.searchTerm = event.target.value;
        this.isOpen = true;
        this.hasSearched = false;
        this.highlightIndex = -1;
        clearTimeout(this._searchTimeout);
        if (this.scope === SCOPE_ALL && this.searchTerm.trim().length < MIN_SEARCH_LENGTH) {
            this.results = [];
            return;
        }
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._searchTimeout = setTimeout(() => this.runSearch(), SEARCH_DELAY);
    }

    async runSearch() {
        const sequence = ++this._searchSequence;
        this.isLoading = true;
        try {
            const results = await search({
                searchTerm: this.searchTerm,
                objectType: this.currentObject,
                scope: this.scope,
                whatId: this.whatId || null
            });
            if (sequence !== this._searchSequence) {
                return;
            }
            this.results = results;
            this.errorMessage = null;
        } catch (error) {
            if (sequence !== this._searchSequence) {
                return;
            }
            this.results = [];
            this.errorMessage = this.reduceError(error);
        } finally {
            if (sequence === this._searchSequence) {
                this.isLoading = false;
                this.hasSearched = true;
                this.highlightIndex = this.availableResults.length ? 0 : -1;
            }
        }
    }

    resetResults() {
        clearTimeout(this._searchTimeout);
        this._searchSequence++;
        this.results = [];
        this.hasSearched = false;
        this.isLoading = false;
        this.highlightIndex = -1;
    }

    handleKeyDown(event) {
        const count = this.availableResults.length;
        switch (event.key) {
            case 'ArrowDown':
                event.preventDefault();
                this.isOpen = true;
                if (count) {
                    this.highlightIndex = (this.highlightIndex + 1) % count;
                }
                break;
            case 'ArrowUp':
                event.preventDefault();
                if (count) {
                    this.highlightIndex = (this.highlightIndex - 1 + count) % count;
                }
                break;
            case 'Enter':
                event.preventDefault();
                if (this.isOpen && this.highlightIndex >= 0 && this.highlightIndex < count) {
                    this.select(this.availableResults[this.highlightIndex]);
                }
                break;
            case 'Escape':
                this.isOpen = false;
                this.objectMenuOpen = false;
                break;
            default:
        }
    }

    // Keeps focus in the input so a click on a result registers before blur closes the list.
    preventBlur(event) {
        event.preventDefault();
    }

    handleFocusOut(event) {
        if (event.relatedTarget && this.template.contains(event.relatedTarget)) {
            return;
        }
        this.isOpen = false;
        this.objectMenuOpen = false;
    }

    // ----- Selection -----

    handleResultClick(event) {
        const result = this.availableResults.find((item) => item.id === event.currentTarget.dataset.id);
        if (result) {
            this.select(result);
        }
    }

    select(result) {
        const selection = { ...result };
        if (this.multiSelect) {
            this.selections = [...this.selections, selection];
        } else {
            this.selections = [selection];
        }
        this.searchTerm = '';
        this.errorMessage = null;
        this.isOpen = false;
        this.resetResults();
        this.notifyFlow();
    }

    handleRemove(event) {
        this.removeSelection(event.currentTarget.dataset.id);
    }

    handlePillRemove(event) {
        this.removeSelection(event.target.name);
    }

    removeSelection(id) {
        this.selections = this.selections.filter((selection) => selection.id !== id);
        this.errorMessage = null;
        this.resetResults();
        this.notifyFlow();
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        Promise.resolve().then(() => {
            const input = this.template.querySelector('input.xva-search-input');
            if (input) {
                input.focus();
            }
        });
    }

    notifyFlow() {
        ['selectedId', 'selectedIds', 'selectedObjectType'].forEach((name) => {
            this.dispatchEvent(new FlowAttributeChangeEvent(name, this[name]));
        });
    }

    reduceError(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        return error && error.message ? error.message : 'Something went wrong while searching.';
    }
}