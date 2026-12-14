Public class UtiityHelperClass{
    
    public static Lead createLead(){
        Lead leadObj = new Lead(Company = 'TestCom',Firstname = 'FN', Lastname = 'LN', Status = 'Open', Email = 'test@gmail.com', 
        LeadSource = 'Advertisement', ProductInterest__c = 'Core', State = 'AR', City = 'city', Street = 'Street', PostalCode = '12345',
        Country = 'United States', Phone = '1234567890', Fax = '123456789', Annual_Estimate__c = 12);
               
        return leadObj;
    }
    
    public static Account createAccount(){
        Account accountObj = new Account(Name = 'TestAccount', HeadQuarter__c = true, Type = 'LawFirm', Core__c = true,BillingStreet = 'Street',BillingCity = 'city',BillingState = 'LA',BillingPostalCode = '12345',Phone = '1234567890',Fax = '123456789');
       accountObj.Atticus__c = true;
       accountObj.GRS__c = true;
       
       
       return accountObj;
    }
    
    public static Contact createContact(String accountId){
        Contact contactObj = new Contact(FirstName = 'fCon', LastName = 'lCon', AccountId = accountId, Core__c = true, Phone = '123456789', 
        Fax = '123456789');
               
        return contactObj;
    }

    public static Hunt_List__c createHuntList(String accountId, String contactId){
        Hunt_List__c huntListObj = new Hunt_List__c(Attorney_Firm_1__c = accountId, Attorney_1__c = contactId, Category__c = 'Grow');
        huntListObj.Firm_Address__Street__s = '123 Main St';
        huntListObj.Firm_Address__City__s = 'Los Angeles';
        huntListObj.Firm_Address__CountryCode__s = 'US';
        huntListObj.Firm_Address__StateCode__s = 'CA';
        huntListObj.Firm_Address__PostalCode__s = '90001';
        huntListObj.Cases_Month_for_Non_healthcare_Med_Liens__c = '1';
        huntListObj.Cases_Month_for_Pre_Set_Funding__c = '1';
        huntListObj.Pre_Lit_Manager__c = 'Test Pre-Lit Manager';
        huntListObj.Litigation_Manger__c = 'Test Litigation Manager';
        huntListObj.Case_Manager_Lead__c = 'Test Case Manager Lead';
        huntListObj.Decision_Maker_for_Medical_Map_Provider__c = 'Test Medical Map Decision Maker';
        huntListObj.Decision_Maker_for_Pre_Set_Funding__c = 'Test Pre-Set Funding Decision Maker';
        huntListObj.PM_Director__c = 'Test PM Director';

        return huntListObj;
    }
    /*
    public static Opportunity createOpportunity(String accountId){
        Opportunity opportunityObj = new Opportunity(Name = 'TestOpp', StageName = 'Prospect', Amount = 12, ProductInterest__c= 'Core', CloseDate = system.today());
               
        return opportunityObj;
    }
    */
    public static Account_Relation__c createAccountRealtion(String accountId, String contactId){
        Account_Relation__c accRelation = new Account_Relation__c(Account__c = accountId, Contact__c = contactId, Role__c = 'Attorney');
               
        return accRelation;  
    }
    
    public static Region_Territory__c createRegionTerritory(){
        Region_Territory__c regionObj = new Region_Territory__c(City__c = 'City', County__c = 'County', GMSA__c = 'GMSA', GMSA_Name__c = 'GMSA_Name', Region__c = 'Region', State__c = 'LA', Territory__c = 'Territory', Zip_Code__c = '12345');
               regionObj.MLRep_UserID__c =null;
        return regionObj;
    }
    
    public static Non_Attorney_Contact__c createNonAttorneyContact(String accountId, String contactId){
        Non_Attorney_Contact__c nonAttObj = new Non_Attorney_Contact__c(Firm_Name__c = accountId, Attorney__c = contactId, PresetID__c = 1111, Role__c = 'Paralegal',Contact__c = contactId);
               
        return nonAttObj;
    }
    
}