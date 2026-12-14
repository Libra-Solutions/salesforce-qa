@IsTest
private class XVA_ActivityWhoLookupControllerTest {
    @TestSetup
    static void setup() {
        XVA_TestDataFactory factory = new XVA_TestDataFactory();

        Contact second = factory.createTestContactDefaults(factory.TestAccount.Id);
        second.FirstName = 'Second';
        second.LastName = 'Person';
        second.Email = 'second.person@example.com';
        insert second;

        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            AccountId = factory.TestAccount.Id,
            StageName = [SELECT ApiName FROM OpportunityStage WHERE IsActive = true ORDER BY SortOrder LIMIT 1].ApiName,
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
        insert new OpportunityContactRole(OpportunityId = opp.Id, ContactId = second.Id, Role = 'Decision Maker', IsPrimary = true);

        insert new Lead(FirstName = 'Lenny', LastName = 'Lead', Company = 'Lead Co');
    }

    @IsTest
    static void relatedContextForAccountIsAvailable() {
        Account acct = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        XVA_ActivityWhoLookupController.RelatedContext context = XVA_ActivityWhoLookupController.getRelatedContext(acct.Id);
        Test.stopTest();

        Assert.isTrue(context.relatedAvailable);
        Assert.areEqual('Account', context.whatObjectType);
    }

    @IsTest
    static void relatedContextForOpportunityDependsOnContactRoles() {
        Opportunity opp = [SELECT Id, AccountId, StageName, CloseDate FROM Opportunity LIMIT 1];
        Opportunity emptyOpp = opp.clone(false, true);
        emptyOpp.Name = 'No Roles';
        insert emptyOpp;

        Test.startTest();
        XVA_ActivityWhoLookupController.RelatedContext withRoles = XVA_ActivityWhoLookupController.getRelatedContext(opp.Id);
        XVA_ActivityWhoLookupController.RelatedContext withoutRoles = XVA_ActivityWhoLookupController.getRelatedContext(emptyOpp.Id);
        Test.stopTest();

        Assert.isTrue(withRoles.relatedAvailable);
        Assert.isFalse(withoutRoles.relatedAvailable);
        Assert.areEqual(XVA_ActivityWhoLookupController.REASON_NO_CONTACT_ROLES, withoutRoles.reason);
    }

    @IsTest
    static void relatedContextForOtherRecordsIsUnavailable() {
        Lead l = [SELECT Id FROM Lead LIMIT 1];

        Test.startTest();
        XVA_ActivityWhoLookupController.RelatedContext noWhat = XVA_ActivityWhoLookupController.getRelatedContext(null);
        XVA_ActivityWhoLookupController.RelatedContext otherWhat = XVA_ActivityWhoLookupController.getRelatedContext(l.Id);
        Test.stopTest();

        Assert.isFalse(noWhat.relatedAvailable);
        Assert.isFalse(otherWhat.relatedAvailable);
        Assert.areEqual(XVA_ActivityWhoLookupController.REASON_NOT_SUPPORTED, otherWhat.reason);
    }

    @IsTest
    static void relatedSearchReturnsAccountContacts() {
        Account acct = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        List<XVA_ActivityWhoLookupController.LookupResult> all =
            XVA_ActivityWhoLookupController.search('', 'Contact', 'Related', acct.Id);
        List<XVA_ActivityWhoLookupController.LookupResult> filtered =
            XVA_ActivityWhoLookupController.search('Second', 'Contact', 'Related', acct.Id);
        Test.stopTest();

        Assert.areEqual(2, all.size());
        Assert.areEqual(1, filtered.size());
        Assert.areEqual('Contact', filtered[0].objectType);
        Assert.isTrue(filtered[0].subtitle.contains('second.person@example.com'));
    }

    @IsTest
    static void relatedSearchReturnsOpportunityContactRoles() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        Test.startTest();
        List<XVA_ActivityWhoLookupController.LookupResult> results =
            XVA_ActivityWhoLookupController.search(null, 'Contact', 'Related', opp.Id);
        Test.stopTest();

        Assert.areEqual(1, results.size());
        Assert.isTrue(results[0].subtitle.startsWith('Decision Maker (Primary)'));
    }

    @IsTest
    static void allSearchUsesSosl() {
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Person' LIMIT 1];
        Lead l = [SELECT Id FROM Lead LIMIT 1];

        Test.startTest();
        Test.setFixedSearchResults(new List<Id>{ c.Id });
        List<XVA_ActivityWhoLookupController.LookupResult> contacts =
            XVA_ActivityWhoLookupController.search('Sec', 'Contact', 'All', null);
        Test.setFixedSearchResults(new List<Id>{ l.Id });
        List<XVA_ActivityWhoLookupController.LookupResult> leads =
            XVA_ActivityWhoLookupController.search('Len', 'Lead', 'All', null);
        Test.setFixedSearchResults(new List<Id>{ UserInfo.getUserId() });
        List<XVA_ActivityWhoLookupController.LookupResult> users =
            XVA_ActivityWhoLookupController.search('Me', 'User', 'All', null);
        List<XVA_ActivityWhoLookupController.LookupResult> tooShort =
            XVA_ActivityWhoLookupController.search('S', 'Contact', 'All', null);
        Test.stopTest();

        Assert.areEqual(c.Id, contacts[0].id);
        Assert.areEqual(l.Id, leads[0].id);
        Assert.areEqual('Lead', leads[0].objectType);
        Assert.areEqual('User', users[0].objectType);
        Assert.isTrue(tooShort.isEmpty());
    }

    @IsTest
    static void unsupportedObjectThrows() {
        Boolean threw = false;
        Test.startTest();
        try {
            XVA_ActivityWhoLookupController.search('Test', 'Account', 'All', null);
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();

        Assert.isTrue(threw);
    }

    @IsTest
    static void getRecordsByIdsKeepsOrder() {
        Contact c = [SELECT Id FROM Contact WHERE LastName = 'Person' LIMIT 1];
        Lead l = [SELECT Id FROM Lead LIMIT 1];
        Id userId = UserInfo.getUserId();

        Test.startTest();
        List<XVA_ActivityWhoLookupController.LookupResult> results =
            XVA_ActivityWhoLookupController.getRecordsByIds(new List<Id>{ l.Id, null, userId, c.Id });
        Test.stopTest();

        Assert.areEqual(3, results.size());
        Assert.areEqual(l.Id, results[0].id);
        Assert.areEqual(userId, results[1].id);
        Assert.areEqual(c.Id, results[2].id);
        Assert.isTrue(XVA_ActivityWhoLookupController.getRecordsByIds(null).isEmpty());
    }

    @IsTest
    static void escapesSearchInput() {
        Assert.areEqual('a\\%b\\_c', XVA_ActivityWhoLookupController.escapeLike('a%b_c'));
        Assert.areEqual('O\\\'Brien \\- Co', XVA_ActivityWhoLookupController.escapeSosl('O\'Brien - Co'));
    }
}