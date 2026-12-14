/**
 * Search and context methods for the xvaActivityWhoLookup LWC.
 *
 * Related scope:
 *  - Account     -> contacts related through AccountContactRelation (direct and indirect)
 *  - Opportunity -> contacts on the opportunity's contact roles
 *  - Anything else has no related contacts.
 */
public with sharing class XVA_ActivityWhoLookupController {
    @TestVisible private static final String SCOPE_RELATED = 'Related';
    @TestVisible private static final Integer MAX_RESULTS = 50;
    @TestVisible private static final Integer MIN_SEARCH_LENGTH = 2;
    private static final String SEPARATOR = ' • ';
    @TestVisible private static final String REASON_NOT_SUPPORTED =
        'Related is only available when the activity is related to an account or opportunity.';
    @TestVisible private static final String REASON_NO_CONTACT_ROLES =
        'Related is unavailable because this opportunity has no contact roles.';

    public class LookupResult {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String subtitle;
        @AuraEnabled public String objectType;
        @AuraEnabled public String iconName;
    }

    public class RelatedContext {
        @AuraEnabled public Boolean relatedAvailable = false;
        @AuraEnabled public String whatObjectType;
        @AuraEnabled public String reason;
    }

    @AuraEnabled
    public static RelatedContext getRelatedContext(Id whatId) {
        RelatedContext context = new RelatedContext();
        if (whatId == null) {
            context.reason = REASON_NOT_SUPPORTED;
            return context;
        }

        SObjectType whatType = whatId.getSobjectType();
        context.whatObjectType = String.valueOf(whatType);
        if (whatType == Account.SObjectType) {
            context.relatedAvailable = true;
        } else if (whatType == Opportunity.SObjectType) {
            Integer roleCount = [
                SELECT COUNT() FROM OpportunityContactRole WHERE OpportunityId = :whatId WITH USER_MODE
            ];
            context.relatedAvailable = roleCount > 0;
            if (!context.relatedAvailable) {
                context.reason = REASON_NO_CONTACT_ROLES;
            }
        } else {
            context.reason = REASON_NOT_SUPPORTED;
        }
        return context;
    }

    @AuraEnabled
    public static List<LookupResult> search(String searchTerm, String objectType, String scope, Id whatId) {
        String term = searchTerm == null ? '' : searchTerm.trim();
        try {
            if (objectType == 'Contact' && scope == SCOPE_RELATED) {
                return searchRelatedContacts(term, whatId);
            }
            if (term.length() < MIN_SEARCH_LENGTH) {
                return new List<LookupResult>();
            }
            return searchAll(term, objectType);
        } catch (Exception e) {
            throw newAuraException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<LookupResult> getRecordsByIds(List<Id> recordIds) {
        List<LookupResult> results = new List<LookupResult>();
        if (recordIds == null || recordIds.isEmpty()) {
            return results;
        }

        Set<Id> contactIds = new Set<Id>();
        Set<Id> leadIds = new Set<Id>();
        Set<Id> userIds = new Set<Id>();
        for (Id recordId : recordIds) {
            if (recordId == null) {
                continue;
            }
            SObjectType recordType = recordId.getSobjectType();
            if (recordType == Contact.SObjectType) {
                contactIds.add(recordId);
            } else if (recordType == Lead.SObjectType) {
                leadIds.add(recordId);
            } else if (recordType == User.SObjectType) {
                userIds.add(recordId);
            }
        }

        Map<Id, SObject> recordsById = new Map<Id, SObject>();
        if (!contactIds.isEmpty()) {
            recordsById.putAll([
                SELECT Id, Name, Account.Name, Phone, Email FROM Contact WHERE Id IN :contactIds WITH USER_MODE
            ]);
        }
        if (!leadIds.isEmpty()) {
            recordsById.putAll([
                SELECT Id, Name, Company, Phone, Email FROM Lead WHERE Id IN :leadIds WITH USER_MODE
            ]);
        }
        if (!userIds.isEmpty()) {
            recordsById.putAll([
                SELECT Id, Name, Title, Email FROM User WHERE Id IN :userIds WITH USER_MODE
            ]);
        }

        // Keep the caller's order so the first Id stays the primary selection.
        for (Id recordId : recordIds) {
            if (recordId != null && recordsById.containsKey(recordId)) {
                results.add(toResult(recordsById.get(recordId), null));
            }
        }
        return results;
    }

    private static List<LookupResult> searchRelatedContacts(String term, Id whatId) {
        List<LookupResult> results = new List<LookupResult>();
        if (whatId == null) {
            return results;
        }

        String namePattern = '%' + escapeLike(term) + '%';
        SObjectType whatType = whatId.getSobjectType();

        if (whatType == Account.SObjectType) {
            // AccountContactRelation holds both direct and indirect relationships.
            for (Contact c : [
                SELECT Id, Name, Account.Name, Phone, Email
                FROM Contact
                WHERE Id IN (SELECT ContactId FROM AccountContactRelation WHERE AccountId = :whatId)
                    AND Name LIKE :namePattern
                WITH USER_MODE
                ORDER BY Name
                LIMIT :MAX_RESULTS
            ]) {
                results.add(toResult(c, null));
            }
        } else if (whatType == Opportunity.SObjectType) {
            Map<Id, Contact> contactsById = new Map<Id, Contact>();
            Map<Id, List<String>> rolesByContact = new Map<Id, List<String>>();
            for (OpportunityContactRole ocr : [
                SELECT ContactId, Role, IsPrimary, Contact.Name, Contact.Account.Name, Contact.Phone, Contact.Email
                FROM OpportunityContactRole
                WHERE OpportunityId = :whatId AND Contact.Name LIKE :namePattern
                WITH USER_MODE
                ORDER BY IsPrimary DESC, Contact.Name
                LIMIT 500
            ]) {
                if (!contactsById.containsKey(ocr.ContactId)) {
                    contactsById.put(ocr.ContactId, ocr.Contact);
                    rolesByContact.put(ocr.ContactId, new List<String>());
                }
                String role = String.isBlank(ocr.Role) ? 'Contact Role' : ocr.Role;
                if (ocr.IsPrimary) {
                    role += ' (Primary)';
                }
                rolesByContact.get(ocr.ContactId).add(role);
            }
            for (Id contactId : contactsById.keySet()) {
                if (results.size() >= MAX_RESULTS) {
                    break;
                }
                results.add(toResult(contactsById.get(contactId), String.join(rolesByContact.get(contactId), ', ')));
            }
        }
        return results;
    }

    private static List<LookupResult> searchAll(String term, String objectType) {
        String returning;
        switch on objectType {
            when 'Contact' {
                returning = 'Contact(Id, Name, Account.Name, Phone, Email LIMIT ' + MAX_RESULTS + ')';
            }
            when 'Lead' {
                returning = 'Lead(Id, Name, Company, Phone, Email WHERE IsConverted = false LIMIT ' + MAX_RESULTS + ')';
            }
            when 'User' {
                returning = 'User(Id, Name, Title, Email WHERE IsActive = true AND UserType = \'Standard\' LIMIT '
                    + MAX_RESULTS + ')';
            }
            when else {
                throw new IllegalArgumentException('Unsupported object: ' + objectType);
            }
        }

        String sosl = 'FIND \'' + escapeSosl(term) + '*\' IN NAME FIELDS RETURNING ' + returning;
        List<LookupResult> results = new List<LookupResult>();
        for (SObject record : Search.query(sosl, AccessLevel.USER_MODE)[0]) {
            results.add(toResult(record, null));
        }
        return results;
    }

    private static LookupResult toResult(SObject record, String prefix) {
        LookupResult result = new LookupResult();
        result.id = record.Id;
        result.name = (String) record.get('Name');

        List<String> details = new List<String>();
        addIfPresent(details, prefix);
        if (record instanceof Contact) {
            Contact c = (Contact) record;
            result.objectType = 'Contact';
            result.iconName = 'standard:contact';
            addIfPresent(details, c.Account?.Name);
            addIfPresent(details, c.Phone);
            addIfPresent(details, c.Email);
        } else if (record instanceof Lead) {
            Lead l = (Lead) record;
            result.objectType = 'Lead';
            result.iconName = 'standard:lead';
            addIfPresent(details, l.Company);
            addIfPresent(details, l.Phone);
            addIfPresent(details, l.Email);
        } else if (record instanceof User) {
            User u = (User) record;
            result.objectType = 'User';
            result.iconName = 'standard:user';
            addIfPresent(details, u.Title);
            addIfPresent(details, u.Email);
        }
        result.subtitle = String.join(details, SEPARATOR);
        return result;
    }

    private static void addIfPresent(List<String> values, String value) {
        if (String.isNotBlank(value)) {
            values.add(value);
        }
    }

    @TestVisible
    private static String escapeLike(String value) {
        return value.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
    }

    @TestVisible
    private static String escapeSosl(String value) {
        String escaped = '';
        String reserved = '?&|!{}[]()^~*:\\"\'+-';
        for (Integer i = 0; i < value.length(); i++) {
            String ch = value.substring(i, i + 1);
            escaped += reserved.contains(ch) ? '\\' + ch : ch;
        }
        return escaped;
    }

    private static AuraHandledException newAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}