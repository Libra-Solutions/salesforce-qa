/**
 * Flow action used by XVA_Log_Activity to save a Task or Event together with its
 * Shared Activities relations in a single transaction.
 *
 *  - whoIds:      every selected Name (WhoId). The first one should already be on the
 *                 record's WhoId; additional contacts become TaskRelation / EventRelation rows.
 *  - attendeeIds: Event invitees (Users, Contacts, Leads) saved as EventRelation rows.
 */
public with sharing class XVA_SaveActivity {
    @TestVisible private static final String TYPE_EVENT = 'Event';

    public class Request {
        @InvocableVariable(label='Activity Type' description='Call, Task or Event. Event saves the Event record, anything else saves the Task record.' required=true)
        public String activityType;

        @InvocableVariable(label='Task' description='Task to insert when Activity Type is Call or Task.')
        public Task activityTask;

        @InvocableVariable(label='Event' description='Event to insert when Activity Type is Event.')
        public Event activityEvent;

        @InvocableVariable(label='Name (Who) Ids' description='All selected contacts or lead. The first should match the record WhoId.')
        public List<String> whoIds;

        @InvocableVariable(label='Attendee Ids' description='Event invitees (Users, Contacts, Leads).')
        public List<String> attendeeIds;
    }

    public class Result {
        @InvocableVariable(label='Activity Id')
        public Id activityId;
    }

    public class SaveException extends Exception {}

    @InvocableMethod(label='XVA Save Activity' description='Saves a Task or Event with its additional contacts and attendees.' category='Activities')
    public static List<Result> save(List<Request> requests) {
        List<SObject> activities = new List<SObject>();
        for (Request request : requests) {
            SObject activity = request.activityType == TYPE_EVENT ? (SObject) request.activityEvent : request.activityTask;
            if (activity == null) {
                throw new SaveException('No ' + (request.activityType == TYPE_EVENT ? 'Event' : 'Task') + ' record was provided to save.');
            }
            activities.add(activity);
        }

        Savepoint sp = Database.setSavepoint();
        try {
            Database.insert(activities, AccessLevel.USER_MODE);
            saveRelations(requests, activities);
        } catch (DmlException e) {
            Database.rollback(sp);
            clearIds(activities);
            throw new SaveException(e.getDmlMessage(0), e);
        } catch (Exception e) {
            Database.rollback(sp);
            clearIds(activities);
            throw new SaveException(e.getMessage(), e);
        }

        List<Result> results = new List<Result>();
        for (SObject activity : activities) {
            Result result = new Result();
            result.activityId = activity.Id;
            results.add(result);
        }
        return results;
    }

    private static void saveRelations(List<Request> requests, List<SObject> activities) {
        List<TaskRelation> taskRelations = new List<TaskRelation>();
        Map<Id, Event> eventsById = new Map<Id, Event>();
        for (SObject activity : activities) {
            if (activity instanceof Event) {
                eventsById.put(activity.Id, (Event) activity);
            }
        }

        // The relation for the primary WhoId is created by Salesforce on insert.
        Map<String, EventRelation> eventRelationsByKey = new Map<String, EventRelation>();
        if (!eventsById.isEmpty()) {
            for (EventRelation existing : [
                SELECT Id, EventId, RelationId, IsParent, IsInvitee
                FROM EventRelation
                WHERE EventId IN :eventsById.keySet()
            ]) {
                eventRelationsByKey.put(relationKey(existing.EventId, existing.RelationId), existing);
            }
        }
        Set<String> changedKeys = new Set<String>();

        for (Integer i = 0; i < requests.size(); i++) {
            Request request = requests[i];
            SObject activity = activities[i];
            Id primaryWhoId = (Id) activity.get('WhoId');

            if (activity instanceof Task) {
                for (Id whoId : toIds(request.whoIds)) {
                    if (whoId != primaryWhoId) {
                        taskRelations.add(new TaskRelation(TaskId = activity.Id, RelationId = whoId));
                    }
                }
                continue;
            }

            Event evt = (Event) activity;
            for (Id whoId : toIds(request.whoIds)) {
                String key = relationKey(evt.Id, whoId);
                EventRelation relation = eventRelationsByKey.get(key);
                if (relation == null) {
                    relation = new EventRelation(EventId = evt.Id, RelationId = whoId, IsInvitee = false);
                    eventRelationsByKey.put(key, relation);
                }
                if (relation.IsParent != true) {
                    relation.IsParent = true;
                    changedKeys.add(key);
                }
            }
            for (Id attendeeId : toIds(request.attendeeIds)) {
                if (attendeeId == evt.OwnerId) {
                    continue;
                }
                String key = relationKey(evt.Id, attendeeId);
                EventRelation relation = eventRelationsByKey.get(key);
                if (relation == null) {
                    relation = new EventRelation(EventId = evt.Id, RelationId = attendeeId, IsParent = false);
                    eventRelationsByKey.put(key, relation);
                }
                if (relation.IsInvitee != true) {
                    relation.IsInvitee = true;
                    changedKeys.add(key);
                }
            }
        }

        List<EventRelation> eventRelationsToInsert = new List<EventRelation>();
        List<EventRelation> eventRelationsToUpdate = new List<EventRelation>();
        for (String key : changedKeys) {
            EventRelation relation = eventRelationsByKey.get(key);
            if (relation.Id == null) {
                eventRelationsToInsert.add(relation);
            } else {
                // Only send updatable fields; user mode rejects EventId/RelationId on update.
                eventRelationsToUpdate.add(
                    new EventRelation(Id = relation.Id, IsParent = relation.IsParent, IsInvitee = relation.IsInvitee)
                );
            }
        }

        if (!taskRelations.isEmpty()) {
            Database.insert(taskRelations, AccessLevel.USER_MODE);
        }
        if (!eventRelationsToInsert.isEmpty()) {
            Database.insert(eventRelationsToInsert, AccessLevel.USER_MODE);
        }
        if (!eventRelationsToUpdate.isEmpty()) {
            Database.update(eventRelationsToUpdate, AccessLevel.USER_MODE);
        }
    }

    private static List<Id> toIds(List<String> values) {
        List<Id> ids = new List<Id>();
        Set<Id> seen = new Set<Id>();
        if (values == null) {
            return ids;
        }
        for (String value : values) {
            if (String.isNotBlank(value) && seen.add((Id) value)) {
                ids.add((Id) value);
            }
        }
        return ids;
    }

    private static String relationKey(Id eventId, Id relationId) {
        return String.valueOf(eventId) + ':' + String.valueOf(relationId);
    }

    // Lets the flow retry after a fault without Salesforce rejecting the rolled-back Ids.
    private static void clearIds(List<SObject> activities) {
        for (SObject activity : activities) {
            activity.Id = null;
        }
    }
}