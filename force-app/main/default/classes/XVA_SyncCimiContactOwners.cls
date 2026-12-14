/**
 * Invocable action used by the "Account - Update Related Contacts" flow to set the owner of the
 * Contacts indirectly related to CTX accounts.
 *
 * Flow passes every interview in the transaction to this action in one call. Cimi contacts are
 * often related to many firm locations, so when several of those Accounts are saved together the
 * same Contact is requested once per Account. Updating it more than 12 times in one DML fails with
 * DUPLICATE_VALUE, so the requests are consolidated here and each Contact is updated once.
 *
 * Runs without sharing to match the system context the record-triggered flow runs in.
 */
public without sharing class XVA_SyncCimiContactOwners {

    public class Request {
        @InvocableVariable(required=true label='Contact Ids')
        public List<Id> contactIds;

        @InvocableVariable(required=true label='New Owner Id')
        public Id newOwnerId;
    }

    @InvocableMethod(
        category='Contact'
        label='Sync Cimi Contact Owners'
        description='Sets the owner on the given Contacts, updating each Contact once even when several requests include it.'
    )
    public static void syncOwners(List<Request> requests) {
        // Candidate owners for each Contact, in request order
        Map<Id, List<Id>> candidateOwnersByContactId = new Map<Id, List<Id>>();
        for (Request req : requests) {
            if (req == null || req.newOwnerId == null || req.contactIds == null) {
                continue;
            }
            for (Id contactId : req.contactIds) {
                if (contactId == null) {
                    continue;
                }
                if (!candidateOwnersByContactId.containsKey(contactId)) {
                    candidateOwnersByContactId.put(contactId, new List<Id>());
                }
                candidateOwnersByContactId.get(contactId).add(req.newOwnerId);
            }
        }

        if (candidateOwnersByContactId.isEmpty()) {
            return;
        }

        List<Contact> contactsToUpdate = new List<Contact>();
        for (Contact con : [SELECT Id, OwnerId, Account.OwnerId FROM Contact WHERE Id IN :candidateOwnersByContactId.keySet()]) {
            Id newOwnerId = chooseOwner(candidateOwnersByContactId.get(con.Id), con.Account?.OwnerId);
            // Skip Contacts that already have the right owner
            if (newOwnerId != con.OwnerId) {
                contactsToUpdate.add(new Contact(Id = con.Id, OwnerId = newOwnerId));
            }
        }

        if (!contactsToUpdate.isEmpty()) {
            update contactsToUpdate;
        }
    }

    // When the Accounts saved together ask for different owners, keep the Contact with its
    // direct Account's owner if that is one of the candidates; otherwise use the first request.
    @TestVisible
    private static Id chooseOwner(List<Id> candidateOwnerIds, Id directAccountOwnerId) {
        if (directAccountOwnerId != null && candidateOwnerIds.contains(directAccountOwnerId)) {
            return directAccountOwnerId;
        }
        return candidateOwnerIds[0];
    }
}