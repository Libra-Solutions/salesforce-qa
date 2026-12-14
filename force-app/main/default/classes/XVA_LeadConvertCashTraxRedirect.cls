/**
 * Requirement: Keep converted leads on the CashTrax account until One Customer goes live.
 *
 * When a lead is converted onto a C3 (Cimi) account that is linked to a CashTrax account
 * (Cimi_Id__c populated, CTXFirmId__c blank, CashTrax_Account__c populated), the converted
 * contact, opportunity, activities and account relations are moved to the linked CashTrax account.
 * When a CashTrax account (or an unlinked account) is chosen, nothing changes.
 *
 * Lead.ConvertedAccountId is read-only, so the lead itself still references the account chosen
 * in the convert window; only the records created/used by the conversion are re-parented.
 *
 * Called from XVA_LeadConvertTrigger. Temporary fix - remove when One Customer goes live.
 */
public class XVA_LeadConvertCashTraxRedirect {

    public static void redirectConvertedLeads(List<Lead> triggerNew, Map<Id, Lead> oldMap) {

        // Leads converted in this transaction
        List<Lead> convertedLeads = new List<Lead>();
        Set<Id> chosenAccountIds = new Set<Id>();
        for (Lead l : triggerNew) {
            if (l.IsConverted && !oldMap.get(l.Id).IsConverted && l.ConvertedAccountId != null) {
                convertedLeads.add(l);
                chosenAccountIds.add(l.ConvertedAccountId);
            }
        }
        if (convertedLeads.isEmpty()) return;

        // C3 account Id => linked CashTrax account Id
        Map<Id, Id> cashTraxByC3Id = new Map<Id, Id>();
        for (Account a : [SELECT Id, CashTrax_Account__c FROM Account
                          WHERE Id IN :chosenAccountIds
                          AND Cimi_Id__c != null
                          AND CTXFirmId__c = null
                          AND CashTrax_Account__c != null]) {
            cashTraxByC3Id.put(a.Id, a.CashTrax_Account__c);
        }
        if (cashTraxByC3Id.isEmpty()) return;

        // Converted contact / opportunity Id => CashTrax account Id
        Map<Id, Id> cashTraxByContactId = new Map<Id, Id>();
        Map<Id, Id> cashTraxByOppId = new Map<Id, Id>();
        for (Lead l : convertedLeads) {
            Id cashTraxId = cashTraxByC3Id.get(l.ConvertedAccountId);
            if (cashTraxId == null) continue;
            if (l.ConvertedContactId != null) cashTraxByContactId.put(l.ConvertedContactId, cashTraxId);
            if (l.ConvertedOpportunityId != null) cashTraxByOppId.put(l.ConvertedOpportunityId, cashTraxId);
        }
        Set<Id> c3AccountIds = cashTraxByC3Id.keySet();

        moveAccountRelations(cashTraxByContactId, c3AccountIds);
        moveContacts(cashTraxByContactId, c3AccountIds);
        moveOpportunities(cashTraxByOppId, c3AccountIds);
        moveActivities(cashTraxByContactId, cashTraxByC3Id);
    }

    // Re-point Account_Relation__c rows (created by LeadTriggerUtilityHandler) from the C3 account
    // to the CashTrax account. If the same contact/role already exists on CashTrax, drop the C3 one.
    private static void moveAccountRelations(Map<Id, Id> cashTraxByContactId, Set<Id> c3AccountIds) {
        if (cashTraxByContactId.isEmpty()) return;

        Set<String> existingKeys = new Set<String>();
        for (Account_Relation__c r : [SELECT Account__c, Contact__c, Role__c FROM Account_Relation__c
                                      WHERE Contact__c IN :cashTraxByContactId.keySet()
                                      AND Account__c IN :cashTraxByContactId.values()]) {
            existingKeys.add(relationKey(r.Account__c, r.Contact__c, r.Role__c));
        }

        List<Account_Relation__c> relationsToUpdate = new List<Account_Relation__c>();
        List<Account_Relation__c> relationsToDelete = new List<Account_Relation__c>();
        for (Account_Relation__c r : [SELECT Id, Account__c, Contact__c, Role__c FROM Account_Relation__c
                                      WHERE Contact__c IN :cashTraxByContactId.keySet()
                                      AND Account__c IN :c3AccountIds]) {
            Id cashTraxId = cashTraxByContactId.get(r.Contact__c);
            String key = relationKey(cashTraxId, r.Contact__c, r.Role__c);
            if (existingKeys.contains(key)) {
                relationsToDelete.add(r);
            } else {
                existingKeys.add(key);
                r.Account__c = cashTraxId;
                relationsToUpdate.add(r);
            }
        }
        if (!relationsToUpdate.isEmpty()) update relationsToUpdate;
        if (!relationsToDelete.isEmpty()) delete relationsToDelete;
    }

    private static void moveContacts(Map<Id, Id> cashTraxByContactId, Set<Id> c3AccountIds) {
        if (cashTraxByContactId.isEmpty()) return;

        // A contact cannot be made direct on an account it already has an indirect relationship with
        List<AccountContactRelation> indirectToDelete = new List<AccountContactRelation>();
        for (AccountContactRelation acr : [SELECT Id, AccountId, ContactId FROM AccountContactRelation
                                           WHERE ContactId IN :cashTraxByContactId.keySet()
                                           AND AccountId IN :cashTraxByContactId.values()
                                           AND IsDirect = false]) {
            if (acr.AccountId == cashTraxByContactId.get(acr.ContactId)) indirectToDelete.add(acr);
        }
        if (!indirectToDelete.isEmpty()) delete indirectToDelete;

        List<Contact> contactsToUpdate = new List<Contact>();
        for (Contact c : [SELECT Id, AccountId FROM Contact
                          WHERE Id IN :cashTraxByContactId.keySet() AND AccountId IN :c3AccountIds]) {
            c.AccountId = cashTraxByContactId.get(c.Id);
            contactsToUpdate.add(c);
        }
        if (!contactsToUpdate.isEmpty()) update contactsToUpdate;
    }

    // Attorney opportunities are deleted by LeadTriggerUtilityHandler, so only surviving ones are moved
    private static void moveOpportunities(Map<Id, Id> cashTraxByOppId, Set<Id> c3AccountIds) {
        if (cashTraxByOppId.isEmpty()) return;

        List<Opportunity> oppsToUpdate = new List<Opportunity>();
        for (Opportunity o : [SELECT Id, AccountId FROM Opportunity
                              WHERE Id IN :cashTraxByOppId.keySet() AND AccountId IN :c3AccountIds]) {
            o.AccountId = cashTraxByOppId.get(o.Id);
            oppsToUpdate.add(o);
        }
        if (!oppsToUpdate.isEmpty()) update oppsToUpdate;
    }

    // Activities for the converted contact that are related to the C3 account (including the ones
    // LeadTriggerUtilityHandler moved off the deleted opportunity) are re-related to CashTrax.
    // Activities with no WhatId follow the contact automatically.
    private static void moveActivities(Map<Id, Id> cashTraxByContactId, Map<Id, Id> cashTraxByC3Id) {
        if (cashTraxByContactId.isEmpty()) return;
        Set<Id> c3AccountIds = cashTraxByC3Id.keySet();

        List<Task> tasksToUpdate = new List<Task>();
        for (Task t : [SELECT Id, WhatId FROM Task
                       WHERE WhoId IN :cashTraxByContactId.keySet() AND WhatId IN :c3AccountIds]) {
            t.WhatId = cashTraxByC3Id.get(t.WhatId);
            tasksToUpdate.add(t);
        }
        if (!tasksToUpdate.isEmpty()) update tasksToUpdate;

        List<Event> eventsToUpdate = new List<Event>();
        for (Event e : [SELECT Id, WhatId FROM Event
                        WHERE WhoId IN :cashTraxByContactId.keySet() AND WhatId IN :c3AccountIds]) {
            e.WhatId = cashTraxByC3Id.get(e.WhatId);
            eventsToUpdate.add(e);
        }
        // Recurring event occurrences can reject the update; don't block the conversion for them
        if (!eventsToUpdate.isEmpty()) {
            for (Database.SaveResult sr : Database.update(eventsToUpdate, false)) {
                if (!sr.isSuccess()) {
                    system.debug('XVA_LeadConvertCashTraxRedirect - error moving event ' + sr.getId() + ': ' + sr.getErrors());
                }
            }
        }
    }

    private static String relationKey(Id accountId, Id contactId, String role) {
        return accountId + '|' + contactId + '|' + role;
    }
}