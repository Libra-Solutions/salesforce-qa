@isTest
public class BatchEventForExeclsheetTest {
	static testMethod void testMethod1() 
        {
        
        Account acc = UtiityHelperClass.createAccount();
        insert acc;
        Contact con = UtiityHelperClass.createContact(acc.Id);
        insert con;
        
        Hunt_List__c objHunt = new Hunt_List__c();
        objHunt.Attorney_Firm_1__c = acc.id;
        objHunt.Attorney_1__c = con.id;
        objHunt.Category__c = 'Grow';
        objHunt.Firm_Address__Street__s = '123 Main St';
        objHunt.Firm_Address__City__s = 'Los Angeles';
        objHunt.Firm_Address__CountryCode__s = 'US';
        objHunt.Firm_Address__StateCode__s = 'CA';
        objHunt.Firm_Address__PostalCode__s = '90001';
        objHunt.Cases_Month_for_Non_healthcare_Med_Liens__c = '1';
        objHunt.Cases_Month_for_Pre_Set_Funding__c = '1';
        objHunt.Pre_Lit_Manager__c = 'Test Pre-Lit Manager';
        objHunt.Litigation_Manger__c = 'Test Litigation Manager';
        objHunt.Case_Manager_Lead__c = 'Test Case Manager Lead';
        objHunt.Decision_Maker_for_Medical_Map_Provider__c = 'Test Medical Map Decision Maker';
        objHunt.Decision_Maker_for_Pre_Set_Funding__c = 'Test Pre-Set Funding Decision Maker';
        objHunt.PM_Director__c = 'Test PM Director';
        insert objHunt;
        
        event evt = new event();
        evt.Subject = 'test';
        evt.Oasis_Event_Purpose__c = 'Meeting - Attorney';
        evt.Oasis_Event_Result__c = 'Level 1';
        evt.StartDateTime = system.now();
        evt.EndDateTime = system.now().addHours(5);
        evt.WhatId = objhunt.id;
        evt.whoId = con.Id;
        insert evt;
        
        evt.StartDateTime = system.now();
        update evt;
            
            Test.startTest();
                BatchEventForExeclsheet obj = new BatchEventForExeclsheet();
                DataBase.executeBatch(obj); 
            Test.stopTest();
     }

}