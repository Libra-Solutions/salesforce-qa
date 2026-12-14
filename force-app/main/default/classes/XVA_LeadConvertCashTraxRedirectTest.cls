@isTest
public class XVA_LeadConvertCashTraxRedirectTest {

    @testSetup
    static void setup() {
        Account ctx = UtiityHelperClass.createAccount();
        ctx.Name = 'CashTrax Firm';
        ctx.CTXFirmId__c = 'ctx1234567890';
        insert ctx;

        Account c3 = UtiityHelperClass.createAccount();
        c3.Name = 'C3 Firm Linked';
        c3.Cimi_Id__c = 'cimi1234567890';
        c3.CashTrax_Account__c = ctx.Id;
        insert c3;

        Account c3Unlinked = UtiityHelperClass.createAccount();
        c3Unlinked.Name = 'C3 Firm Unlinked';
        c3Unlinked.Cimi_Id__c = 'cimi0987654321';
        insert c3Unlinked;
    }

    private static Account getAccount(String name) {
        return [SELECT Id FROM Account WHERE Name = :name LIMIT 1];
    }

    private static Lead createLead(String recordTypeName) {
        Lead led = UtiityHelperClass.createLead();
        led.RecordTypeId = Schema.SObjectType.Lead.getRecordTypeInfosByName().get(recordTypeName).getRecordTypeId();
        insert led;
        return led;
    }

    private static Database.LeadConvertResult convert(Id leadId, Id accountId, Id contactId) {
        Database.LeadConvert lc = new Database.LeadConvert();
        lc.setLeadId(leadId);
        lc.setAccountId(accountId);
        if (contactId != null) lc.setContactId(contactId);
        LeadStatus convertStatus = [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true LIMIT 1];
        lc.setConvertedStatus(convertStatus.MasterLabel);
        Database.LeadConvertResult lcr = Database.convertLead(lc);
        System.assert(lcr.isSuccess(), 'Lead conversion failed: ' + lcr.getErrors());
        return lcr;
    }

    @isTest
    static void testLinkedC3AccountMovesContactAndActivities() {
        Account ctx = getAccount('CashTrax Firm');
        Account c3 = getAccount('C3 Firm Linked');
        Lead led = createLead('Attorney');
        Task t = new Task(Subject = 'Intro call', WhoId = led.Id, Status = 'Completed');
        insert t;

        Test.startTest();
        Database.LeadConvertResult lcr = convert(led.Id, c3.Id, null);
        Test.stopTest();

        Contact con = [SELECT AccountId FROM Contact WHERE Id = :lcr.getContactId()];
        System.assertEquals(ctx.Id, con.AccountId, 'Contact should be moved to the CashTrax account');

        for (Task movedTask : [SELECT WhatId FROM Task WHERE WhoId = :lcr.getContactId()]) {
            System.assertNotEquals(c3.Id, movedTask.WhatId, 'No activity should remain on the C3 account');
        }
        System.assertEquals(0, [SELECT COUNT() FROM Account_Relation__c WHERE Account__c = :c3.Id AND Contact__c = :lcr.getContactId()],
            'No account relation should remain on the C3 account');
    }

    @isTest
    static void testLinkedC3AccountMovesOpportunity() {
        Account ctx = getAccount('CashTrax Firm');
        Account c3 = getAccount('C3 Firm Linked');
        Lead led = createLead('Provider');

        Test.startTest();
        Database.LeadConvertResult lcr = convert(led.Id, c3.Id, null);
        Test.stopTest();

        System.assertEquals(ctx.Id, [SELECT AccountId FROM Contact WHERE Id = :lcr.getContactId()].AccountId,
            'Contact should be moved to the CashTrax account');
        if (lcr.getOpportunityId() != null) {
            System.assertEquals(ctx.Id, [SELECT AccountId FROM Opportunity WHERE Id = :lcr.getOpportunityId()].AccountId,
                'Opportunity should be moved to the CashTrax account');
        }
    }

    @isTest
    static void testLinkedC3AccountMovesExistingContactAndRelation() {
        Account ctx = getAccount('CashTrax Firm');
        Account c3 = getAccount('C3 Firm Linked');
        Contact existing = UtiityHelperClass.createContact(c3.Id);
        insert existing;
        Account_Relation__c rel = new Account_Relation__c(Account__c = c3.Id, Contact__c = existing.Id, Role__c = 'Attorney');
        insert rel;
        Event e = new Event(Subject = 'Lunch', WhoId = existing.Id, WhatId = c3.Id,
            StartDateTime = System.now(), EndDateTime = System.now().addHours(1));
        insert e;
        Lead led = createLead('Attorney');

        Test.startTest();
        convert(led.Id, c3.Id, existing.Id);
        Test.stopTest();

        System.assertEquals(ctx.Id, [SELECT AccountId FROM Contact WHERE Id = :existing.Id].AccountId,
            'Existing contact should be moved to the CashTrax account');
        System.assertEquals(ctx.Id, [SELECT Account__c FROM Account_Relation__c WHERE Id = :rel.Id].Account__c,
            'Account relation should be moved to the CashTrax account');
        System.assertEquals(ctx.Id, [SELECT WhatId FROM Event WHERE Id = :e.Id].WhatId,
            'Event should be moved to the CashTrax account');
    }

    @isTest
    static void testCashTraxAccountChosenNothingChanges() {
        Account ctx = getAccount('CashTrax Firm');
        Lead led = createLead('Attorney');

        Test.startTest();
        Database.LeadConvertResult lcr = convert(led.Id, ctx.Id, null);
        Test.stopTest();

        System.assertEquals(ctx.Id, [SELECT AccountId FROM Contact WHERE Id = :lcr.getContactId()].AccountId,
            'Contact should stay on the CashTrax account');
    }

    @isTest
    static void testUnlinkedC3AccountNothingChanges() {
        Account c3Unlinked = getAccount('C3 Firm Unlinked');
        Lead led = createLead('Attorney');

        Test.startTest();
        Database.LeadConvertResult lcr = convert(led.Id, c3Unlinked.Id, null);
        Test.stopTest();

        System.assertEquals(c3Unlinked.Id, [SELECT AccountId FROM Contact WHERE Id = :lcr.getContactId()].AccountId,
            'Contact should stay on the C3 account when it has no linked CashTrax account');
    }

    @isTest
    static void testNonConversionUpdateIgnored() {
        Lead led = createLead('Attorney');
        Map<Id, Lead> oldMap = new Map<Id, Lead>{ led.Id => led.clone(true, true) };

        Test.startTest();
        XVA_LeadConvertCashTraxRedirect.redirectConvertedLeads(new List<Lead>{ led }, oldMap);
        Test.stopTest();

        System.assertEquals(false, [SELECT IsConverted FROM Lead WHERE Id = :led.Id].IsConverted);
    }
}