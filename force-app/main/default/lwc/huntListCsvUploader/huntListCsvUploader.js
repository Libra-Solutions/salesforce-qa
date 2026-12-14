import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import saveHuntListRows from '@salesforce/apex/HuntListCsvUploadController.saveHuntListRows';

export default class HuntListCsvUploader extends NavigationMixin(LightningElement) {
    fileName = '';
    rows = [];
    validationErrors = [];
    uploadErrors = [];
    isUploading = false;

    requiredHeaders = [
        'Firm Name',
        'Firm Address',
        'Postal Code',
        'City',
        'State',
        'Firm Location ID',
        'Category',
        'Oasis Dir',
        'PM Director',
        'Total Orig - YTD',
        'Previous Yr Forecast Orig',
        'Current Year Budget Orig',
        'CMS',
        'CMS Integrated',
        'How many cases per month does your law firm utilize non-healthcare medical liens on?',
        'How many cases per month does your law firm utilize pre-set funding on?',
        "Who's the pre-lit manager?",
        "Who's the litigation manager?",
        'Who is the case manager lead?',
        'Who handles medical map/provider decisions?',
        'Who handles pre-set funding decisions?',
        'Does law firm use competitors for PM or PF?'
    ];

    requiredRowFields = [
        'Firm Name',
        'Firm Location ID',
        'Oasis Dir',
        'PM Director',
        'Total Orig - YTD',
        'Previous Yr Forecast Orig',
        'Current Year Budget Orig'
    ];

    get uploadDisabled() {
        return this.rows.length === 0 || this.isUploading || this.validationErrors.length > 0;
    }

    get jsonPreview() {
        const previewRows = this.rows.slice(0, 2);
        return JSON.stringify(previewRows, null, 2);
    }

    get hasUploadErrors() {
        return this.uploadErrors.length > 0;
    }

    get hasErrors() {
        return this.validationErrors.length > 0 || this.uploadErrors.length > 0;
    }

    get displayErrors() {
        return [...this.validationErrors, ...this.uploadErrors];
    }

    handleFileChange(event) {
        const file = event.target.files && event.target.files[0];
        if (!file) {
            return;
        }

        this.fileName = file.name;
        this.validationErrors = [];
        this.uploadErrors = [];
        const reader = new FileReader();
        reader.onload = () => {
            try {
                const csvText = String(reader.result || '');
                const parsedRows = this.parseCsv(csvText);
                const headerErrors = this.validateHeaders(parsedRows.headers);

                if (headerErrors.length > 0) {
                    this.rows = [];
                    this.validationErrors = headerErrors;
                    this.uploadErrors = [];
                    this.showToast(
                        'CSV Validation Errors',
                        `Found ${headerErrors.length} missing required column(s). Please review before uploading.`,
                        'error'
                    );
                    return;
                }

                const rowErrors = this.validateRows(parsedRows.rows);

                this.rows = parsedRows.rows;
                this.validationErrors = rowErrors;
                this.uploadErrors = [];
                console.log('Parsed CSV Rows:', this.rows);

                if (rowErrors.length > 0) {
                    this.showToast(
                        'CSV Validation Errors',
                        `Found ${rowErrors.length} validation issue(s). Please review before uploading.`,
                        'error'
                    );
                } else {
                    this.showToast(
                        'CSV Parsed',
                        `Converted CSV to JavaScript array with ${this.rows.length} row(s).`,
                        'success'
                    );
                }
            } catch (error) {
                this.rows = [];
                this.validationErrors = [];
                this.uploadErrors = [];
                this.showToast('CSV Error', this.getErrorMessage(error), 'error');
            }
        };
        reader.onerror = () => {
            this.rows = [];
            this.validationErrors = [];
            this.uploadErrors = [];
            this.showToast('File Error', 'Unable to read the selected file.', 'error');
        };

        reader.readAsText(file);
    }

    async handleUpload() {
        if (this.validationErrors.length > 0) {
            this.showToast('Validation Error', 'Fix CSV validation errors before uploading.', 'error');
            return;
        }

        if (this.rows.length === 0) {
            this.uploadErrors = [];
            this.showToast('Nothing to Upload', 'Upload a CSV file first.', 'warning');
            return;
        }

        this.isUploading = true;
        try {
            const result = await saveHuntListRows({ rowsJson: JSON.stringify(this.rows) });
            const message = `Processed ${result.totalRows} row(s). Success: ${result.successCount}, Errors: ${result.errorCount}.`;

            this.uploadErrors = result.errorCount > 0 ? result.errors || [] : [];

            this.showToast('Upload Complete', message, result.errorCount > 0 ? 'warning' : 'success');
        } catch (error) {
            this.uploadErrors = [];
            this.showToast('Upload Failed', this.getErrorMessage(error), 'error');
        } finally {
            this.isUploading = false;
        }
    }

    handleOpenHuntListView() {
        this[NavigationMixin.Navigate](
            {
                type: 'standard__objectPage',
                attributes: {
                    objectApiName: 'Hunt_List__c',
                    actionName: 'list'
                },
                state: {
                    filterName: 'Recent'
                }
            }
        );
    }

    parseCsv(csvText) {
        const rows = [];
        let currentCell = '';
        let currentRow = [];
        let inQuotes = false;

        const pushCell = () => {
            currentRow.push(currentCell);
            currentCell = '';
        };

        const pushRow = () => {
            if (currentRow.length > 0 && currentRow.some((cell) => cell.trim() !== '')) {
                rows.push(currentRow.map((cell) => cell.trim()));
            }
            currentRow = [];
        };

        const normalized = csvText.replace(/\r\n/g, '\n').replace(/\r/g, '\n');

        for (let i = 0; i < normalized.length; i += 1) {
            const char = normalized[i];
            const next = normalized[i + 1];

            if (char === '"') {
                if (inQuotes && next === '"') {
                    currentCell += '"';
                    i += 1;
                } else {
                    inQuotes = !inQuotes;
                }
            } else if (char === ',' && !inQuotes) {
                pushCell();
            } else if (char === '\n' && !inQuotes) {
                pushCell();
                pushRow();
            } else {
                currentCell += char;
            }
        }

        pushCell();
        pushRow();

        if (rows.length === 0) {
            throw new Error('The CSV is empty.');
        }

        const headers = rows[0];
        const dataRows = rows.slice(1);
        const output = dataRows.map((row) => {
            const rowObject = {};
            headers.forEach((header, index) => {
                rowObject[header] = row[index] || '';
            });
            return rowObject;
        });

        return { headers, rows: output };
    }

    validateHeaders(headers) {
        const normalize = (value) => String(value || '').trim().toLowerCase();
        const headerSet = new Set(headers.map(normalize));

        const missing = this.requiredHeaders.filter(
            (expected) => !headerSet.has(normalize(expected))
        );

        return missing.map((header) => `Missing required column header: ${header}`);
    }

    validateRows(rows) {
        const errors = [];

        rows.forEach((row, index) => {
            const rowNumber = index + 1;
            const missingFields = this.requiredRowFields.filter((fieldName) => {
                const value = row[fieldName];
                return String(value == null ? '' : value).trim() === '';
            });

            if (missingFields.length > 0) {
                errors.push(
                    `Row ${rowNumber}: missing required field data for ${missingFields.join(', ')}.`
                );
            }

            let postalCodeValue = String(row['Postal Code'] == null ? '' : row['Postal Code']).trim();
            // Convert 9-digit ZIP+4 without a dash (123452345) to 12345-2345
            if (/^\d{9}$/.test(postalCodeValue)) {
                postalCodeValue = `${postalCodeValue.slice(0, 5)}-${postalCodeValue.slice(5)}`;
                row['Postal Code'] = postalCodeValue;
            }
            if (postalCodeValue !== '' && !/^\d{5}(-\d{4})?$/.test(postalCodeValue)) {
                errors.push(
                    `Row ${rowNumber}: Postal Code must be in the format 12345 or 12345-6789.`
                );
            }
        });

        return errors;
    }

    getErrorMessage(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        if (error && error.message) {
            return error.message;
        }
        return 'Unknown error';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title,
                message,
                variant
            })
        );
    }
}