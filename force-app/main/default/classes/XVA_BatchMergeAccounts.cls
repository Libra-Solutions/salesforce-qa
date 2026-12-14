global class XVA_BatchMergeAccounts implements Database.Batchable<sObject>, Database.Stateful {
    //public boolean faulty = false;

    private static final String JOB_NAME = 'XVA_BatchMergeAccounts';
    private static final Integer DEFAULT_BATCH_SIZE = 200;

    //number of accounts waiting to be merged when this run started - used to stop re-queueing when a run makes no progress
    private Integer remainingAtStart;

    @TestVisible private static Boolean requeued = false;

    global Database.QueryLocator start(Database.BatchableContext bc) {

        XVA_Job_Orchestration.StartJobOrchestration(new List<string>{JOB_NAME});
        remainingAtStart = countAccountsToMerge();

        return Database.getQueryLocator([SELECT Id, needs_to_be_merged__c, merge_to__c, FirmId__c, BillingStreet,BillingCity,BillingState,BillingPostalCode,BillingCountry, street2__c,
                                        Type, ParentId, source_of_creation__c, HeadQuarter__c, phone, website, fax, UsingPortal__c, Description, Case_Mgmt_Software__c, target_level__c, 
                                        Provider_Merge_To__c, Provider_Id_c__c,
                                                                                                            (SELECT Id, AccountId, whatId FROM Tasks ),
                                                                                                            (SELECT Id, whatId FROM Events),
                                                                                                            //(SELECT Id, Contact.AccountId, AccountId, IsActive, ContactId, IsDirect, EndDate, Roles, StartDate FROM AccountContactRelations),
                                                                                                            (SELECT Id, AccountId FROM Contacts),
                                                                                                            (SELECT Id, Account__c FROM Account_Relations__r),
                                                                                                            (SELECT Id, firm_name__c FROM Non_Attorney_Contacts__r),
                                                                                                            (SELECT Id, AccountId FROM Opportunities),
                                                                                                            (SELECT Id, LinkedEntityId FROM ContentDocumentLinks)
                                                                                                            FROM Account
                                                                                                            WHERE 
                                                                                                            (merge_to__c != null or Provider_Merge_To__c != null) AND 
                                                                                                            needs_to_be_merged__c = true]);
    }
    
    global void execute(Database.BatchableContext bc, List<Account> scope) {
        processBatches(bc, scope);
    }



    
    global void processBatches(Database.BatchableContext bc, List<Account> scope) {
        List<Account> accountsToUpdate = new List<Account>();
        List<AccountContactRelation> accConRelToUpdate = new List<AccountContactRelation>();
        List<Task> tasksToUpdate = new List<Task>();
        List<Event> eventsToUpdate = new List<Event>();
        List<Contact> contactsToUpdate = new List<Contact>();
        List<Account_Relation__c> attorneyProvidersToUpdate = new List<Account_Relation__c>();
        List<Non_Attorney_Contact__c> nonAttorneyContactsToUpdate = new List<Non_Attorney_Contact__c>();
        List<Opportunity> opportunitiesToUpdate = new List<Opportunity>();
        List<ContentDocumentLink> contentDocumentLinksToInsert = new List<ContentDocumentLink>();
        List<contact> conlist = new List<contact>();
        Set<Id> sourceIds = new Map<Id, Account>(scope).keySet();
        Set<String> accMergeToSet = new Set<String>();
        Set<string> accProviderMergeToSet = new Set<string>();
        Map<String, Account> mergeToMap = new Map<String, Account>();
        Map<String, Account> mergeFromMap = new Map<String, Account>();
        Map<string, Account> providerMergeFromMap = new Map<string, Account>();
        Map<id, string> errorMessages = new Map<Id, string>();
        //accounts merged away (deleted) during this chunk - anything involving them is skipped
        Set<Id> mergedAwayIds = new Set<Id>();

        //merge chains (A -> B -> C): if another pending account still merges into this source, defer this source so the
        //end of the chain merges first. Merging B into C first would delete B and orphan A. The re-run in finish() picks it up.
        Set<Id> deferredIds = getSourcesThatAreStillMergeTargets(scope);
        if (!deferredIds.isEmpty()) {
            system.debug('deferring ' + deferredIds.size() + ' account(s) that other pending accounts still merge into');
            List<Account> readyToMerge = new List<Account>();
            for (Account acc : scope) {
                if (!deferredIds.contains(acc.Id)) readyToMerge.add(acc);
            }
            scope = readyToMerge;
        }

        for(Account acc: scope){
            if (acc.Merge_To__c != null) {
                accMergeToSet.add(acc.merge_to__c);
                mergeFromMap.put(acc.merge_to__c, acc);
            }

            if (acc.Provider_Merge_To__c != null) {
                accProviderMergeToSet.add(acc.Provider_Merge_To__c);
                providerMergeFromMap.put(acc.Provider_Merge_To__c, acc);
            }
        }


        List<Account> cimiAccMergeToList = [Select Id, needs_to_be_merged__c, merge_to__c, FirmId__c, BillingStreet, BillingState, BillingCity, BillingCountry, BillingPostalCode, street2__c,
        Type, ParentId, source_of_creation__c, HeadQuarter__c, phone, website, fax, UsingPortal__c, Description, Case_Mgmt_Software__c, target_level__c,
        Provider_Id_c__c
        FROM Account
        WHERE FirmId__c IN :accMergeToSet or Id IN :accMergeToSet
        or Provider_Id_c__c in :accProviderMergeToSet or Id in :accProviderMergeToSet
        ];

        Map<Id, Account> mergeToMapOfACRS = new Map<Id, Account>([Select Id, 
        Provider_Id_c__c,
        (SELECT Id, Contact.AccountId, AccountId, IsActive, ContactId, IsDirect, EndDate, Roles, StartDate FROM AccountContactRelations)
        FROM Account
        WHERE FirmId__c IN :accMergeToSet 
        or Id IN :accMergeToSet 
        or Provider_Id_c__c in :accProviderMergeToSet or Id in :accProviderMergeToSet
        ]);

        /* Arohi Code
        
        List<Account> mergeToAccounts = [
                SELECT Id FROM Account 
                WHERE FirmId__c IN :accMergeToSet 
           ]; 

           Set<Id> mergeToAccountIds = new Set<Id>();
           for (Account a : mergeToAccounts) {
                mergeToAccountIds.add(a.Id)
           }

           List<AccountContactRelation> acrList = [
               SELECT Id, ContactId, AccountId, IsDirect, EndDate, oles, StartDate
               FROM AccountContactRelation
               WHERE AccountId IN :mergeToAccountIds
           ];

           Map<Id, List<AccountContactRelation>> acrMap = new Map<Id, List<AccountContactRelation>>();
           
           for(AccountContactRelation acr :acrList) {
               
               if (!acrMap.containskey(acr.AccountId)){
                acrMap.put(acr.AccountId, new List<AccountContactRelation>());
               }
           acrMap.get(acr.AccountId).add(acr);
           }
    
            */

        //get global list of ACRS for all accounts in this batch - sources and the merge-to accounts found above.
        //(accMergeToSet holds FirmId / Provider Id values, not Salesforce Ids, so it can't be used to find the merge-to accounts' ACRs)
        Set<Id> mergeToIds = new Map<Id, Account>(cimiAccMergeToList).keySet();
        List<AccountContactRelation> acrs = [SELECT Id, Contact.AccountId, AccountId, IsActive, ContactId, IsDirect, EndDate, Roles, StartDate
                                                    FROM AccountContactRelation
                                                    WHERE AccountId IN :mergeToIds or AccountId in :sourceIds];

                                                    
        Map<Id, List<AccountContactRelation>> acrMap = new Map<Id, List<AccountContactRelation>>();
        for(AccountContactRelation acr : acrs) {
            if (!acrMap.containsKey(acr.AccountId)) {
                acrMap.put(acr.AccountId, new List<AccountContactRelation>());
            }
            acrMap.get(acr.AccountId).add(acr);
        }                                               



        system.debug('cimi merge to list size '+cimiAccMergeToList.size());
        for(Account acc : cimiAccMergeToList){
            List<AccountContactRelation> acrsToDelete = new List<AccountContactRelation>();

            mergeToMap.put(acc.FirmId__c,acc);
            Account mergeFromAccount = GetMergeFromAccount(mergeFromMap, providerMergeFromMap, acc);

            if(mergeFromAccount == null) {
                system.debug('no merge from account found for merge to account: ' + acc.Id);
                continue;
            }

            if (mergedAwayIds.contains(acc.Id) || mergedAwayIds.contains(mergeFromAccount.Id) || acc.Id == mergeFromAccount.Id) {
                system.debug('skipping merge of ' + mergeFromAccount.Id + ' into ' + acc.Id + ' - one of them was already merged away in this batch');
                continue;
            }

            acc.BillingStreet = (acc.BillingStreet == null) ? (mergeFromAccount.BillingStreet == null ? acc.BillingStreet : mergeFromAccount.BillingStreet) : acc.BillingStreet;
            acc.BillingCity = (acc.BillingCity == null) ? (mergeFromAccount.BillingCity == null ? acc.BillingCity : mergeFromAccount.BillingCity) : acc.BillingCity;
            acc.BillingState = (acc.BillingState == null) ? (mergeFromAccount.BillingState == null ? acc.BillingState : mergeFromAccount.BillingState) : acc.BillingState;
            acc.BillingPostalCode = (acc.BillingPostalCode == null) ? (mergeFromAccount.BillingPostalCode == null ? acc.BillingPostalCode : mergeFromAccount.BillingPostalCode) : acc.BillingPostalCode;
            acc.street2__c = (acc.street2__c == null) ? (mergeFromAccount.street2__c == null ? acc.street2__c : mergeFromAccount.street2__c) : acc.street2__c;
            acc.BillingCountry = (acc.BillingCountry == null) ? (mergeFromAccount.BillingCountry == null ? acc.BillingCountry : mergeFromAccount.BillingCountry) : acc.BillingCountry;
            acc.Type = (acc.Type == null) ? (mergeFromAccount.Type == null ? acc.Type : mergeFromAccount.Type) : acc.Type;
            //acc.ParentId = (acc.ParentId == null) ? (mergeFromAccount.ParentId == null ? acc.ParentId : mergeFromAccount.ParentId) : acc.ParentId;
            acc.source_of_creation__c = (acc.source_of_creation__c == null) ? (mergeFromAccount.source_of_creation__c == null ? acc.source_of_creation__c : mergeFromAccount.source_of_creation__c) : acc.source_of_creation__c;
            //acc.HeadQuarter__c = (acc.HeadQuarter__c == null) ? (mergeFromAccount.HeadQuarter__c == null ? acc.HeadQuarter__c : mergeFromAccount.HeadQuarter__c) : acc.HeadQuarter__c;
            acc.phone = (acc.phone == null) ? (mergeFromAccount.phone == null ? acc.phone : mergeFromAccount.phone) : acc.phone;
            acc.website = (acc.website == null) ? (mergeFromAccount.website == null ? acc.website : mergeFromAccount.website) : acc.website;
            acc.fax = (!String.isBlank(acc.fax)) ? acc.fax : (!String.isBlank(mergeFromAccount.fax)) ? mergeFromAccount.fax : acc.fax;
            acc.UsingPortal__c = (acc.UsingPortal__c == null) ? (mergeFromAccount.UsingPortal__c == null ? acc.UsingPortal__c : mergeFromAccount.UsingPortal__c) : acc.UsingPortal__c;
            acc.Description = (acc.Description == null) ? (mergeFromAccount.Description == null ? acc.Description : mergeFromAccount.Description) : acc.Description;
            acc.Case_Mgmt_Software__c = (acc.Case_Mgmt_Software__c == null) ? (mergeFromAccount.Case_Mgmt_Software__c == null ? acc.Case_Mgmt_Software__c : mergeFromAccount.Case_Mgmt_Software__c) : acc.Case_Mgmt_Software__c;
            acc.target_level__c = (acc.target_level__c == null) ? (mergeFromAccount.target_level__c == null ? acc.target_level__c : mergeFromAccount.target_level__c) : acc.target_level__c;

            Set<Id> toContactIds = new Set<Id>();
            Set<Id> fromContactIds = new Set<Id>();

            /* removing to avoid child query issue 

            if (mergeFromAccount.AccountContactRelations != null) 
            {
                system.debug('merge from account relations: ' + mergeFromAccount.AccountContactRelations.size());
                for (AccountContactRelation acr : mergeFromAccount.AccountContactRelations) 
                {
                    fromContactIds.add(acr.ContactId);
                    if (!acr.IsDirect && acr.Contact.AccountId == acc.Id) acrsToDelete.add(acr);
                }
            } */

            if (acrMap.containsKey(mergeFromAccount.Id)) {
                system.debug('merge from account relations from map: ' + acrMap.get(mergeFromAccount.Id).size());
                for (AccountContactRelation acr : acrMap.get(mergeFromAccount.Id)) 
                {
                    fromContactIds.add(acr.ContactId);
                    if (!acr.IsDirect && acr.Contact.AccountId == acc.Id) acrsToDelete.add(acr);
                }
            }



            if (acrMap.containsKey(acc.Id)) {
                system.debug('merge to account relations: ' + acrMap.get(acc.Id).size());
                for (AccountContactRelation acr : acrMap.get(acc.Id)) 
                {
                    
                    if (!acr.IsDirect 
                        && (acr.Contact.AccountId == mergeFromAccount.Id || fromContactIds.contains(acr.ContactId))
                    ) acrsToDelete.add(acr);
                }
            }
           
            /*
             List<AccountContactRelation> mergeToACRs = acrMap.get(acc.Id);

      if (mergeToACRs != null) {
          system.debug('merge to account relations: ' + mergeToACRs.size());
          for (AccountContactRelation acr : mergeToACRs) {
              if (!acr.IsDirect 
                    && (acr.Contact.AccountId == mergeFromAccount.Id || fromContactIds.contains(acr.ContactId))
              ) {
              acrsToDelete.add(acr);
              }
        }
      
             */
            
            system.debug('removing account contact relations');
            system.debug(acrsToDelete.size());

            try{
                if (!acrsToDelete.isEmpty()) delete acrsToDelete;
                Merge acc mergeFromAccount;
                mergedAwayIds.add(mergeFromAccount.Id);
            }catch(Exception e){
                system.debug('merge error '+e.getMessage());
                string message = e.getMessage();
                errorMessages.put(acc.Id, message.length() > 255 ? message.substring(0, 255) : message);

            }
            
        }
       
        if (errorMessages.keySet().size() > 0) {
            List<Account> accountsToUpdateWithErrors = new List<Account>();
            for (Id accId : errorMessages.keySet()) {
                
                Account accToUpdate = new Account(Id = accId, Merge_Error__c = errorMessages.get(accId));
                accountsToUpdateWithErrors.add(accToUpdate);
            }
            //allOrNone = false: one bad record (e.g. already deleted) must not roll back every merge in the chunk
            for (Database.SaveResult sr : Database.update(accountsToUpdateWithErrors, false)) {
                if (!sr.isSuccess()) system.debug('could not save merge error: ' + sr.getErrors());
            }
        }

    }

    //source accounts in this scope that another pending account (in or out of this scope) still merges into
    @TestVisible
    private Set<Id> getSourcesThatAreStillMergeTargets(List<Account> scope) {
        Map<String, Id> mergeKeyToSource = new Map<String, Id>();
        Map<String, Id> providerKeyToSource = new Map<String, Id>();
        for (Account acc : scope) {
            mergeKeyToSource.put(acc.Id, acc.Id);
            mergeKeyToSource.put(String.valueOf(acc.Id).left(15), acc.Id);
            providerKeyToSource.put(acc.Id, acc.Id);
            providerKeyToSource.put(String.valueOf(acc.Id).left(15), acc.Id);
            if (acc.FirmId__c != null) mergeKeyToSource.put(acc.FirmId__c, acc.Id);
            if (acc.Provider_Id_c__c != null) providerKeyToSource.put(acc.Provider_Id_c__c, acc.Id);
        }

        Set<Id> deferred = new Set<Id>();
        for (Account pointer : [SELECT Id, Merge_To__c, Provider_Merge_To__c FROM Account
                                WHERE needs_to_be_merged__c = true
                                AND (Merge_To__c IN :mergeKeyToSource.keySet() OR Provider_Merge_To__c IN :providerKeyToSource.keySet())]) {
            Id target = mergeKeyToSource.get(pointer.Merge_To__c);
            if (target == null) target = providerKeyToSource.get(pointer.Provider_Merge_To__c);
            //an account pointing at itself is not a chain
            if (target != null && target != pointer.Id) deferred.add(target);
        }
        return deferred;
    }

    private Account GetMergeFromAccount(Map<string, Account> cimiMergeFromMap, Map<string, Account> providerMergeFromMap, Account mergeToAccount) 
    {
        for(string key : cimiMergeFromMap.keySet()) 
        {
            Account cimiFromAccount = cimiMergeFromMap.get(key);
            if (IsSalesforceId(cimiFromAccount.Merge_To__c) && mergeToAccount.Id == cimiFromAccount.Merge_To__c) return cimiFromAccount;
            if (mergeToAccount.FirmId__c != null && mergeToAccount.FirmId__c == cimiFromAccount.Merge_To__c) return cimiFromAccount;
            
        }

        for(string key: providerMergeFromMap.keySet()) 
        {
            Account providerFromAccount = providerMergeFromMap.get(key);
            if (IsSalesforceId(providerFromAccount.Provider_Merge_To__c) && mergeToAccount.Id == providerFromAccount.Provider_Merge_To__c) return providerFromAccount;
            if (mergeToAccount.Provider_Id_c__c != null && mergeToAccount.Provider_Id_c__c == providerFromAccount.Provider_Merge_To__c) return providerFromAccount;
        }

        return null;
    }

    private boolean IsSalesforceId(string testString) {
        try {
            Id idStr = testString;
            return true;
        } catch(Exception ex) {
            return false;
        }
    }
    
    private Integer countAccountsToMerge() {
        return [SELECT COUNT() FROM Account
                WHERE (merge_to__c != null or Provider_Merge_To__c != null) AND needs_to_be_merged__c = true];
    }

    //batch size configured on the Job_Orchestration__c record for this job - same source XVA_Job_Orchestration.TriggerBatchJobs uses
    @TestVisible private Integer getBatchSize() {
        List<Job_Orchestration__c> jobs = [SELECT Batch_Size__c FROM Job_Orchestration__c WHERE Apex_Job_Name__c = :JOB_NAME LIMIT 1];
        if (!jobs.isEmpty() && jobs[0].Batch_Size__c != null && jobs[0].Batch_Size__c > 0) {
            return Integer.valueOf(jobs[0].Batch_Size__c);
        }
        return DEFAULT_BATCH_SIZE;
    }

    global void finish(Database.BatchableContext bc)
    {
        Integer remaining = countAccountsToMerge();

        //there are still accounts that need to be merged (e.g. several accounts merging into the same target - only one is merged per run)
        //queue up another merge job, but only if this run made progress so unmergeable accounts can't cause an endless loop
        if (remaining > 0 && (remainingAtStart == null || remaining < remainingAtStart)) {
            system.debug('accounts still to merge: ' + remaining + ' (was ' + remainingAtStart + ') - queueing another merge job');
            requeued = true;
            //a test method can only run one batch, so the chained run is only started outside of tests
            if (!Test.isRunningTest()) Database.executeBatch(new XVA_BatchMergeAccounts(), getBatchSize());
            return;
        }

        String message = (remaining > 0)
            ? JOB_NAME + ' has completed. ' + remaining + ' account(s) could not be merged - check Merge_To__c / Provider_Merge_To__c and Merge_Error__c.'
            : JOB_NAME + ' has completed successfully.';
        XVA_Job_Orchestration.EndJobOrchestration(new Map<string, string>{JOB_NAME => message});
    }
}