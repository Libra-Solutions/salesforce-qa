@isTest
public class XVA_SyncCimiContactOwnersTest {

    // Salesforce allows at most 12 records to be updated more than once in one DML, so share
    // more Contacts than that across the CTX locations
    private static final Integer CTX_ACCOUNT_COUNT = 15;
    private static final Integer SHARED_CONTACT_COUNT = 20;

    @testSetup
    static void setupTestData() {
        List<User> users = new List<User>{
            createUser('Original', 'Owner', 'orig'),
            createUser('New', 'Owner', 'newo'),
            createUser('Cimi', 'Owner', 'cimi'),
            createUser('API', 'ONLY USER', 'apit'),
            createUser('Other', 'Owner', 'othr')
        };
        // Insert users in their own context to avoid mixed DML with the records below
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert users;
        }

        Account cimiAccount = new Account(Name = 'Cimi Firm', OwnerId = users[2].Id, IsActive__c = true);
        insert cimiAccount;

        List<Account> ctxAccounts = new List<Account>();
        for (Integer i = 0; i < CTX_ACCOUNT_COUNT; i++) {
            ctxAccounts.add(new Account(
                Name = 'CTX Location ' + i,
                OwnerId = users[0].Id,
                CTXFirmId__c = String.valueOf(900000 + i),
                Cimi_Account__c = cimiAccount.Id,
                IsActive__c = true
            ));
        }
        insert ctxAccounts;

        // Cimi contacts belong directly to the Cimi account and indirectly to every CTX location
        List<Contact> cimiContacts = new List<Contact>();
        for (Integer i = 0; i < SHARED_CONTACT_COUNT; i++) {
            cimiContacts.add(new Contact(FirstName = 'Shared', LastName = 'Contact ' + i, AccountId = cimiAccount.Id));
        }
        insert cimiContacts;

        List<AccountContactRelation> relations = new List<AccountContactRelation>();
        for (Account ctxAccount : ctxAccounts) {
            for (Contact con : cimiContacts) {
                relations.add(new AccountContactRelation(AccountId = ctxAccount.Id, ContactId = con.Id));
            }
        }
        insert relations;
    }

    @isTest
    static void bulkOwnerChangeOnSharedContactsUpdatesEachContactOnce() {
        User newOwner = getUser('newo');
        List<Account> ctxAccounts = [SELECT Id FROM Account WHERE CTXFirmId__c != null AND Name LIKE 'CTX Location %'];
        for (Account acc : ctxAccounts) {
            acc.OwnerId = newOwner.Id;
        }

        Test.startTest();
        update ctxAccounts;
        Test.stopTest();

        for (Contact con : getSharedContacts()) {
            System.assertEquals(newOwner.Id, con.OwnerId, 'Cimi contact should take the CTX account owner');
        }
    }

    @isTest
    static void bulkOwnerChangeToDifferentOwnersDoesNotFail() {
        Id newOwnerId = getUser('newo').Id;
        Id otherOwnerId = getUser('othr').Id;
        List<Account> ctxAccounts = [SELECT Id FROM Account WHERE CTXFirmId__c != null AND Name LIKE 'CTX Location %' ORDER BY Name];
        for (Integer i = 0; i < ctxAccounts.size(); i++) {
            ctxAccounts[i].OwnerId = Math.mod(i, 2) == 0 ? newOwnerId : otherOwnerId;
        }

        // Locations reassigned to different reps in one save previously failed with
        // DUPLICATE_VALUE: Maximum number of duplicate updates in one batch (12 allowed)
        Test.startTest();
        update ctxAccounts;
        Test.stopTest();

        for (Contact con : getSharedContacts()) {
            System.assert(con.OwnerId == newOwnerId || con.OwnerId == otherOwnerId, 'Cimi contact should take one of the new CTX account owners');
        }
    }

    @isTest
    static void bulkReassignToApiOnlyUserSetsCimiAccountOwner() {
        User apiOnlyUser = getUser('apit');
        User cimiOwner = getUser('cimi');
        List<Account> ctxAccounts = [SELECT Id FROM Account WHERE CTXFirmId__c != null AND Name LIKE 'CTX Location %'];
        for (Account acc : ctxAccounts) {
            acc.OwnerId = apiOnlyUser.Id;
        }

        Test.startTest();
        update ctxAccounts;
        Test.stopTest();

        for (Contact con : getSharedContacts()) {
            System.assertEquals(cimiOwner.Id, con.OwnerId, 'Cimi contact should take the Cimi account owner when the CTX account goes to API ONLY USER');
        }
    }

    @isTest
    static void conflictingRequestsPreferDirectAccountOwner() {
        User otherOwner = getUser('newo');
        User cimiOwner = getUser('cimi');
        List<Contact> contacts = getSharedContacts();
        setOwner(contacts, getUser('orig').Id);

        List<Id> contactIds = new List<Id>(new Map<Id, Contact>(contacts).keySet());
        Test.startTest();
        XVA_SyncCimiContactOwners.syncOwners(new List<XVA_SyncCimiContactOwners.Request>{
            buildRequest(contactIds, otherOwner.Id),
            buildRequest(contactIds, cimiOwner.Id)
        });
        Test.stopTest();

        for (Contact con : getSharedContacts()) {
            System.assertEquals(cimiOwner.Id, con.OwnerId, 'Direct Account owner should win when requests conflict');
        }
    }

    @isTest
    static void conflictingRequestsWithoutDirectOwnerUseFirstRequest() {
        Id firstOwnerId = getUser('newo').Id;
        Id secondOwnerId = getUser('orig').Id;
        Id directAccountOwnerId = getUser('cimi').Id;

        System.assertEquals(firstOwnerId, XVA_SyncCimiContactOwners.chooseOwner(new List<Id>{ firstOwnerId, secondOwnerId }, directAccountOwnerId));
        System.assertEquals(firstOwnerId, XVA_SyncCimiContactOwners.chooseOwner(new List<Id>{ firstOwnerId, secondOwnerId }, null));
    }

    @isTest
    static void contactsAlreadyOwnedByTargetAreNotUpdated() {
        User cimiOwner = getUser('cimi');
        List<Contact> contacts = getSharedContacts();
        setOwner(contacts, cimiOwner.Id);

        Test.startTest();
        XVA_SyncCimiContactOwners.syncOwners(new List<XVA_SyncCimiContactOwners.Request>{
            buildRequest(new List<Id>(new Map<Id, Contact>(contacts).keySet()), cimiOwner.Id)
        });
        Integer dmlStatements = Limits.getDmlStatements();
        Test.stopTest();

        System.assertEquals(0, dmlStatements, 'No update should run when owners already match');
    }

    @isTest
    static void emptyOrIncompleteRequestsDoNothing() {
        XVA_SyncCimiContactOwners.Request missingOwner = new XVA_SyncCimiContactOwners.Request();
        missingOwner.contactIds = new List<Id>{ getSharedContacts()[0].Id };
        XVA_SyncCimiContactOwners.Request missingContacts = new XVA_SyncCimiContactOwners.Request();
        missingContacts.newOwnerId = UserInfo.getUserId();

        Test.startTest();
        XVA_SyncCimiContactOwners.syncOwners(new List<XVA_SyncCimiContactOwners.Request>{ missingOwner, missingContacts, null });
        Integer dmlStatements = Limits.getDmlStatements();
        Test.stopTest();

        System.assertEquals(0, dmlStatements, 'Incomplete requests should not update anything');
    }

    private static XVA_SyncCimiContactOwners.Request buildRequest(List<Id> contactIds, Id ownerId) {
        XVA_SyncCimiContactOwners.Request req = new XVA_SyncCimiContactOwners.Request();
        req.contactIds = contactIds;
        req.newOwnerId = ownerId;
        return req;
    }

    private static void setOwner(List<Contact> contacts, Id ownerId) {
        for (Contact con : contacts) {
            con.OwnerId = ownerId;
        }
        update contacts;
    }

    private static List<Contact> getSharedContacts() {
        return [SELECT Id, OwnerId FROM Contact WHERE FirstName = 'Shared' AND Account.Name = 'Cimi Firm'];
    }

    private static User getUser(String aliasPrefix) {
        return [SELECT Id FROM User WHERE Alias = :aliasPrefix AND Email = 'xva.synccimi@example.com' LIMIT 1];
    }

    private static User createUser(String firstName, String lastName, String alias) {
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        return new User(
            FirstName = firstName,
            LastName = lastName,
            Alias = alias,
            Email = 'xva.synccimi@example.com',
            Username = alias + '.' + String.valueOf(Crypto.getRandomInteger()).replace('-', '') + '@xva-synccimi.test',
            ProfileId = standardProfile.Id,
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
    }
}