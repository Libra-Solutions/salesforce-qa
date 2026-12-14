@isTest
public with sharing class XVA_BatchMergeAccountsTest {

    @isTest
    static void testBatchMergeAccounts() {
        // Create test accounts
        Account account1 = new Account(Name = 'Test Account 1', merge_to__c = 'cimi123', needs_to_be_merged__c = true);
        Account account2 = new Account(Name = 'Test Account 2', FirmId__c = 'cimi123');
        Account account3 = new Account(Name = 'Test Account 3', FirmId__c = 'cimi234');
        Account account5 = new Account(Name = 'Test Account 5', Provider_Merge_To__c = 'prov123', Needs_To_Be_Merged__c = true);
        Account account6 = new Account(Name = 'Test Account 6', Provider_Id_c__c = 'prov123');
        Account account7 = new Account(Name = 'Test Account 7', Merge_To__c = 'missing1', Needs_To_Be_Merged__c = true);

        insert new List<Account> { account1, account2, account3, account5, account6, account7 };

        Account account4 = new Account(Name = 'Test Account 4', merge_to__c = account3.Id, needs_to_be_merged__c = true);
        insert account4; 

        // Create test contacts
        Contact contact1 = new Contact(LastName = 'Test Contact 1', AccountId = account1.Id);
        Contact contact2 = new Contact(LastName = 'Test Contact 2', AccountId = account2.Id);
        insert new List<Contact> { contact1, contact2 };



        AccountContactRelation acr = new AccountContactRelation(AccountId = account1.Id, ContactId = contact2.Id, Roles = 'Influencer');
        AccountContactRelation acr2 = new AccountContactRelation(AccountId = account4.Id, ContactId = contact2.Id, Roles = 'Influencer');
        AccountContactRelation acr3 = new AccountContactRelation(AccountId = account3.Id, ContactId = contact2.Id, Roles = 'Influencer');

        List<AccountContactRelation> acrsToInsert = new List<AccountContactRelation> { acr, acr2, acr3};

        insert acrsToInsert;

        // Custom merge accounts
        XVA_BatchMergeAccounts xbma = new XVA_BatchMergeAccounts();
        Test.startTest();
        Database.executeBatch(xbma);
        Test.stopTest();

        // Verify that the merge was successful
        System.assert(true, [SELECT Id, accountId FROM Contact WHERE Id = :contact1.Id].accountId == [SELECT Id, accountId FROM Contact WHERE Id = :contact2.Id].accountId);

        // Progress was made but account7 (missing target) is still waiting, so another run is queued
        System.assert(XVA_BatchMergeAccounts.requeued, 'Expected another merge run to be queued while progress is being made');
    }

    @isTest
    static void testRequeuesWhenSeveralAccountsMergeIntoSameTarget() {
        Job_Orchestration__c jo = new Job_Orchestration__c(Apex_Job_Name__c = 'XVA_BatchMergeAccounts', Batch_Size__c = 50);
        insert jo;

        Account target = new Account(Name = 'Target', FirmId__c = 'firm100');
        Account source1 = new Account(Name = 'Source 1', Merge_To__c = 'firm100', Needs_To_Be_Merged__c = true);
        Account source2 = new Account(Name = 'Source 2', Merge_To__c = 'firm100', Needs_To_Be_Merged__c = true);
        insert new List<Account> { target, source1, source2 };

        Test.startTest();
        Database.executeBatch(new XVA_BatchMergeAccounts(), 50);
        Test.stopTest();

        // only one source is merged per run - the other one must be picked up by a re-run
        Integer stillWaiting = [SELECT COUNT() FROM Account WHERE Merge_To__c = 'firm100' AND Needs_To_Be_Merged__c = true];
        System.assertEquals(1, stillWaiting, 'Expected one source account to be merged per run');
        System.assert(XVA_BatchMergeAccounts.requeued, 'Expected another merge run to be queued');
        System.assertEquals('Running', [SELECT Job_Status__c FROM Job_Orchestration__c WHERE Id = :jo.Id].Job_Status__c);
    }

    @isTest
    static void testMergeChainMergesEndOfChainFirst() {
        // A -> B -> C, all in the same chunk: A must merge into B first, B is deferred to the next run
        Account c = new Account(Name = 'Chain C', FirmId__c = 'chainC');
        Account b = new Account(Name = 'Chain B', FirmId__c = 'chainB', Merge_To__c = 'chainC', Needs_To_Be_Merged__c = true);
        Account a = new Account(Name = 'Chain A', FirmId__c = 'chainA', Merge_To__c = 'chainB', Needs_To_Be_Merged__c = true);
        insert new List<Account> { c, b, a };

        Test.startTest();
        Database.executeBatch(new XVA_BatchMergeAccounts(), 50);
        Test.stopTest();

        Account deletedA = [SELECT Id, IsDeleted, MasterRecordId FROM Account WHERE Id = :a.Id ALL ROWS];
        System.assert(deletedA.IsDeleted, 'A should have been merged away');
        System.assertEquals(b.Id, deletedA.MasterRecordId, 'A should merge into B (end of the chain first)');

        Account stillPendingB = [SELECT Id, IsDeleted, Needs_To_Be_Merged__c FROM Account WHERE Id = :b.Id ALL ROWS];
        System.assert(!stillPendingB.IsDeleted, 'B must wait for the next run');
        System.assert(stillPendingB.Needs_To_Be_Merged__c);
        System.assert(XVA_BatchMergeAccounts.requeued, 'B should be picked up by a re-run');
    }

    @isTest
    static void testFirmIdMergeRemovesDuplicateContactRelations() {
        // source's contact also has an indirect relation on the target - without cleanup the merge fails with
        // "These accounts have the same related contact"
        Account target = new Account(Name = 'ACR Target', FirmId__c = 'acrT');
        Account source = new Account(Name = 'ACR Source', FirmId__c = 'acrS', Merge_To__c = 'acrT', Needs_To_Be_Merged__c = true);
        insert new List<Account> { target, source };

        Contact sourceContact = new Contact(LastName = 'Source Contact', AccountId = source.Id);
        insert sourceContact;
        insert new AccountContactRelation(AccountId = target.Id, ContactId = sourceContact.Id, Roles = 'Influencer');

        Test.startTest();
        Database.executeBatch(new XVA_BatchMergeAccounts(), 50);
        Test.stopTest();

        Account mergedSource = [SELECT IsDeleted, MasterRecordId FROM Account WHERE Id = :source.Id ALL ROWS];
        System.assert(mergedSource.IsDeleted, 'Source should be merged: ' + [SELECT Merge_Error__c FROM Account WHERE Id = :target.Id].Merge_Error__c);
        System.assertEquals(target.Id, mergedSource.MasterRecordId);
        System.assertEquals(target.Id, [SELECT AccountId FROM Contact WHERE Id = :sourceContact.Id].AccountId);
    }

    @isTest
    static void testDeferredSourcesIncludeChainsOnly() {
        Account target = new Account(Name = 'T', FirmId__c = 'defT');
        Account middle = new Account(Name = 'M', FirmId__c = 'defM', Merge_To__c = 'defT', Needs_To_Be_Merged__c = true);
        Account leaf = new Account(Name = 'L', FirmId__c = 'defL', Merge_To__c = 'defM', Needs_To_Be_Merged__c = true);
        Account self = new Account(Name = 'S', FirmId__c = 'defS', Merge_To__c = 'defS', Needs_To_Be_Merged__c = true);
        insert new List<Account> { target, middle, leaf, self };

        Set<Id> deferred = new XVA_BatchMergeAccounts().getSourcesThatAreStillMergeTargets(
            [SELECT Id, FirmId__c, Provider_Id_c__c FROM Account WHERE Id IN :new List<Id>{ middle.Id, leaf.Id, self.Id }]);

        System.assertEquals(new Set<Id>{ middle.Id }, deferred, 'Only the middle of the chain should be deferred');
    }

    @isTest
    static void testStopsWhenNoProgressIsMade() {
        Job_Orchestration__c jo = new Job_Orchestration__c(Apex_Job_Name__c = 'XVA_BatchMergeAccounts', Batch_Size__c = 50);
        insert jo;

        insert new Account(Name = 'Orphan', Merge_To__c = 'nosuchfirm', Needs_To_Be_Merged__c = true);

        Test.startTest();
        Database.executeBatch(new XVA_BatchMergeAccounts(), 50);
        Test.stopTest();

        System.assert(!XVA_BatchMergeAccounts.requeued, 'A run that merges nothing must not queue another run');
        Job_Orchestration__c result = [SELECT Job_Status__c, Trigger_Job__c FROM Job_Orchestration__c WHERE Id = :jo.Id];
        System.assertEquals('Completed', result.Job_Status__c);
        System.assertEquals(false, result.Trigger_Job__c);
    }

    @isTest
    static void testBatchSizeComesFromJobOrchestration() {
        XVA_BatchMergeAccounts job = new XVA_BatchMergeAccounts();
        System.assertEquals(200, job.getBatchSize(), 'Defaults to 200 when no orchestration record exists');

        insert new Job_Orchestration__c(Apex_Job_Name__c = 'XVA_BatchMergeAccounts', Batch_Size__c = 25);
        System.assertEquals(25, job.getBatchSize());
    }

}