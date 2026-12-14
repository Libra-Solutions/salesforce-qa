import { LightningElement, api } from 'lwc';
import { FlowAttributeChangeEvent, FlowNavigationNextEvent } from 'lightning/flowSupport';

const TILES = [
    {
        value: 'Call',
        label: 'Log a Call',
        description: 'Record a call that already happened.',
        iconName: 'standard:log_a_call'
    },
    {
        value: 'Event',
        label: 'New Event',
        description: 'Schedule a meeting or appointment.',
        iconName: 'standard:event'
    },
    {
        value: 'Task',
        label: 'New Task',
        description: 'Create a to-do with a due date.',
        iconName: 'standard:task'
    }
];

/**
 * Flow screen tiles for choosing Log a Call, New Event or New Task.
 * Clicking a tile sets Activity Type and moves to the next screen.
 */
export default class XvaActivityTypeTiles extends LightningElement {
    @api activityType;
    @api availableActions = [];

    get tiles() {
        return TILES.map((tile) => {
            const selected = tile.value === this.activityType;
            return {
                ...tile,
                selected: String(selected),
                className: `xva-tile${selected ? ' xva-tile_selected' : ''}`
            };
        });
    }

    @api
    validate() {
        return this.activityType ? { isValid: true } : { isValid: false, errorMessage: 'Choose an activity.' };
    }

    handleSelect(event) {
        this.activityType = event.currentTarget.dataset.value;
        this.dispatchEvent(new FlowAttributeChangeEvent('activityType', this.activityType));
        if (this.availableActions.includes('NEXT')) {
            this.dispatchEvent(new FlowNavigationNextEvent());
        }
    }
}