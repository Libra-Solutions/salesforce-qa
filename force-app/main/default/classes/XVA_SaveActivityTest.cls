@IsTest
private class XVA_SaveActivityTest {
    @TestSetup
    static void setup() {
        XVA_TestDataFactory factory = new XVA_TestDataFactory();

        Contact second = factory.createTestContactDefaults(factory.TestAccount.Id);
        second.LastName = 'Second';
        insert second;

        insert new Lead(FirstName = 'Lenny', LastName = 'Lead', Company = 'Lead Co');
    }

    @IsTest
    static void savesTaskWithAdditionalContacts() {
        Account acct = [SELECT Id FROM Account LIMIT 1];
        List<Contact> contacts = [SELECT Id FROM Contact ORDER BY LastName];

        XVA_SaveActivity.Request request = new XVA_SaveActivity.Request();
        request.activityType = 'Call';
        request.activityTask = new Task(
            Subject = 'Call',
            Status = 'Completed',
            Priority = 'Normal',
            OwnerId = UserInfo.getUserId(),
            WhatId = acct.Id,
            WhoId = contacts[0].Id
        );
        request.whoIds = new List<String>{ contacts[0].Id, contacts[1].Id, contacts[1].Id };

        Test.startTest();
        List<XVA_SaveActivity.Result> results = XVA_SaveActivity.save(new List<XVA_SaveActivity.Request>{ request });
        Test.stopTest();

        Id taskId = results[0].activityId;
        Assert.isNotNull(taskId);
        Assert.areEqual(2, [SELECT COUNT() FROM TaskRelation WHERE TaskId = :taskId AND IsWhat = false]);
    }

    @IsTest
    static void savesEventWithContactsAndAttendees() {
        Account acct = [SELECT Id FROM Account LIMIT 1];
        List<Contact> contacts = [SELECT Id FROM Contact ORDER BY LastName];
        Lead l = [SELECT Id FROM Lead LIMIT 1];
        Datetime start = Datetime.now().addHours(1);

        XVA_SaveActivity.Request request = new XVA_SaveActivity.Request();
        request.activityType = 'Event';
        request.activityEvent = new Event(
            Subject = 'Meeting',
            StartDateTime = start,
            EndDateTime = start.addHours(1),
            OwnerId = UserInfo.getUserId(),
            WhatId = acct.Id,
            WhoId = contacts[0].Id
        );
        request.whoIds = new List<String>{ contacts[0].Id, contacts[1].Id };
        // The primary contact is also invited, and the owner is skipped.
        request.attendeeIds = new List<String>{ contacts[0].Id, l.Id, UserInfo.getUserId() };

        Test.startTest();
        List<XVA_SaveActivity.Result> results = XVA_SaveActivity.save(new List<XVA_SaveActivity.Request>{ request });
        Test.stopTest();

        Id eventId = results[0].activityId;
        Map<Id, EventRelation> relations = new Map<Id, EventRelation>();
        for (EventRelation relation : [
            SELECT RelationId, IsParent, IsInvitee FROM EventRelation WHERE EventId = :eventId
        ]) {
            relations.put(relation.RelationId, relation);
        }

        Assert.isTrue(relations.get(contacts[0].Id).IsParent);
        Assert.isTrue(relations.get(contacts[0].Id).IsInvitee);
        Assert.isTrue(relations.get(contacts[1].Id).IsParent);
        Assert.isFalse(relations.get(contacts[1].Id).IsInvitee);
        Assert.isTrue(relations.get(l.Id).IsInvitee);
        Assert.isFalse(relations.containsKey(UserInfo.getUserId()));
    }

    @IsTest
    static void missingRecordThrows() {
        XVA_SaveActivity.Request request = new XVA_SaveActivity.Request();
        request.activityType = 'Event';
        request.activityTask = new Task(Subject = 'Wrong record');

        Boolean threw = false;
        Test.startTest();
        try {
            XVA_SaveActivity.save(new List<XVA_SaveActivity.Request>{ request });
        } catch (XVA_SaveActivity.SaveException e) {
            threw = true;
        }
        Test.stopTest();

        Assert.isTrue(threw);
    }

    @IsTest
    static void failedSaveRollsBack() {
        Lead l = [SELECT Id FROM Lead LIMIT 1];
        Account acct = [SELECT Id FROM Account LIMIT 1];

        // A lead can't be combined with a Related To record.
        XVA_SaveActivity.Request request = new XVA_SaveActivity.Request();
        request.activityType = 'Task';
        request.activityTask = new Task(Subject = 'Task', Status = 'Open', Priority = 'Normal', WhoId = l.Id, WhatId = acct.Id);
        request.whoIds = new List<String>{ l.Id };

        Boolean threw = false;
        Test.startTest();
        try {
            XVA_SaveActivity.save(new List<XVA_SaveActivity.Request>{ request });
        } catch (XVA_SaveActivity.SaveException e) {
            threw = true;
        }
        Test.stopTest();

        Assert.isTrue(threw);
        Assert.isNull(request.activityTask.Id);
        Assert.areEqual(0, [SELECT COUNT() FROM Task WHERE Subject = 'Task']);
    }
}