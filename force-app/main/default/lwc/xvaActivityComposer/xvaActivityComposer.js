import { LightningElement, api } from 'lwc';
import { RefreshEvent } from 'lightning/refresh';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import XvaActivityFlowModal from 'c/xvaActivityFlowModal';

const BUTTONS = [
    { activityType: 'Call', label: 'Log a Call', iconName: 'standard:log_a_call' },
    { activityType: 'Event', label: 'New Event', iconName: 'standard:event' },
    { activityType: 'Task', label: 'New Task', iconName: 'standard:task' }
];

/**
 * Icon buttons that replace the standard activity composer (Log a Call, New Event, New Task).
 * Each opens the XVA_Log_Activity flow in a modal. Fires "activitysaved" after a save so the
 * XVA_ActivityComposer Aura wrapper can refresh the activity timeline.
 */
export default class XvaActivityComposer extends LightningElement {
    @api recordId;

    buttons = BUTTONS;
    isOpen = false;

    async handleClick(event) {
        if (this.isOpen) {
            return;
        }
        const button = BUTTONS.find((item) => item.activityType === event.currentTarget.dataset.type);
        this.isOpen = true;
        try {
            const result = await XvaActivityFlowModal.open({
                size: 'medium',
                label: button.label,
                activityType: button.activityType,
                recordId: this.recordId
            });
            if (result === 'finished') {
                this.refreshPage();
            }
        } finally {
            this.isOpen = false;
        }
    }

    refreshPage() {
        this.dispatchEvent(new CustomEvent('activitysaved'));
        this.dispatchEvent(new RefreshEvent());
        if (this.recordId) {
            notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        }
    }
}