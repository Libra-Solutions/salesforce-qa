/**
 * Saves activities the way XVA_Log_Activity does, as a Provider Sales user. That profile can only
 * use the Provider record types, so this catches record type and field access problems before users do.
 */
@IsTest
private class XVA_ProviderActivityTest {
    private static User providerUser() {
        List<Profile> profiles = [SELECT Id FROM Profile WHERE Name = 'Provider Sales' LIMIT 1];
        if (profiles.isEmpty()) {
            return null;
        }
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        return new User(
            ProfileId = profiles[0].Id,
            LastName = 'Provider Test',
            Alias = 'prvtst',
            Email = 'provider.test.' + unique + '@example.com',
            Username = 'provider.test.' + unique + '@example.com.xva',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/New_York',
            UserPermissionsInteractionUser = true
        );
    }

    private static XVA_GetActivityRecordType.Result recordTypeFor(String objectApiName, String preferred) {
        XVA_GetActivityRecordType.Request request = new XVA_GetActivityRecordType.Request();
        request.objectApiName = objectApiName;
        request.preferredDeveloperNames = preferred;
        return XVA_GetActivityRecordType.getRecordType(new List<XVA_GetActivityRecordType.Request>{ request })[0];
    }

    private static Id save(String activityType, Task taskRecord, Event eventRecord) {
        XVA_SaveActivity.Request request = new XVA_SaveActivity.Request();
        request.activityType = activityType;
        request.activityTask = taskRecord;
        request.activityEvent = eventRecord;
        return XVA_SaveActivity.save(new List<XVA_SaveActivity.Request>{ request })[0].activityId;
    }

    @IsTest
    static void providerUserCanLogCallAndCreateTaskAndEvent() {
        User u = providerUser();
        if (u == null) {
            return; // Org without the Provider Sales profile.
        }
        insert u;

        // Events need a contact (org validation); owned by the test user so they can see it.
        XVA_TestDataFactory factory = new XVA_TestDataFactory();
        Contact c = factory.TestContact;
        c.OwnerId = u.Id;
        update c;

        System.runAs(u) {
            Test.startTest();
            XVA_GetActivityRecordType.Result callType = recordTypeFor('Task', 'Log_Call,Log_Call_Provider');
            Task call = new Task(
                RecordTypeId = callType.recordTypeId,
                Subject = 'Provider call',
                Oasis_Type__c = 'Call',
                Status = 'Completed',
                Priority = 'Normal',
                OwnerId = u.Id
            );
            if (callType.isProvider) {
                call.Type = 'Call';
            }
            Id callId = save('Call', call, null);

            XVA_GetActivityRecordType.Result taskType = recordTypeFor('Task', 'Task,Task_Provider');
            Task todo = new Task(
                RecordTypeId = taskType.recordTypeId,
                Subject = 'Provider task',
                Oasis_Type__c = 'Task',
                Status = 'Open',
                Priority = 'Normal',
                OwnerId = u.Id
            );
            if (taskType.isProvider) {
                todo.Type = 'Task';
            }
            Id taskId = save('Task', todo, null);

            XVA_GetActivityRecordType.Result eventType = recordTypeFor('Event', 'Event,Event_Provider');
            Datetime start = Datetime.now().addHours(1);
            Event meeting = new Event(
                RecordTypeId = eventType.recordTypeId,
                Subject = 'Provider meeting',
                Oasis_Type__c = 'Event',
                StartDateTime = start,
                EndDateTime = start.addHours(1),
                OwnerId = u.Id,
                WhoId = c.Id
            );
            if (eventType.isProvider) {
                meeting.Type = 'Meeting';
            }
            Id eventId = save('Event', null, meeting);
            Test.stopTest();

            Assert.isNotNull(callId);
            Assert.isNotNull(taskId);
            Assert.isNotNull(eventId);
            Assert.areEqual(callType.recordTypeId, [SELECT RecordTypeId FROM Task WHERE Id = :callId].RecordTypeId);
            Assert.areEqual(eventType.recordTypeId, [SELECT RecordTypeId FROM Event WHERE Id = :eventId].RecordTypeId);
        }
    }
}