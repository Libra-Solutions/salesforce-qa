import { api } from 'lwc';
import LightningModal from 'lightning/modal';

const FINISHED = ['FINISHED', 'FINISHED_SCREEN'];

/**
 * Modal that runs XVA_Log_Activity for one activity type. Closes with "finished" when the flow ends.
 */
export default class XvaActivityFlowModal extends LightningModal {
    @api recordId;
    @api activityType;

    get inputVariables() {
        const variables = [
            { name: 'activityType', type: 'String', value: this.activityType },
            // The composer refreshes the page itself; the flow's Aura refresh action can't run here.
            { name: 'skipPageRefresh', type: 'Boolean', value: true }
        ];
        if (this.recordId) {
            variables.push({ name: 'recordId', type: 'String', value: this.recordId });
        }
        return variables;
    }

    handleStatusChange(event) {
        if (FINISHED.includes(event.detail.status)) {
            this.close('finished');
        }
    }
}