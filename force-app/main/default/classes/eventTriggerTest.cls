@isTest
public class eventTriggerTest{
    
    static testMethod void testMethod1(){
    
        Account acc = UtiityHelperClass.createAccount();
        insert acc;
        Contact con = UtiityHelperClass.createContact(acc.Id);
        insert con;
        
        Hunt_List__c objHunt = UtiityHelperClass.createHuntList(acc.Id, con.Id);
        insert objHunt;
        
        event evt = new event();
        evt.Subject = 'test';
        evt.Oasis_Event_Purpose__c = 'Meeting - Attorney';
        evt.Oasis_Event_Result__c = 'Level 1';
        evt.StartDateTime = system.now();
        evt.EndDateTime = system.now().addHours(5);
        evt.WhatId = objhunt.id;
        evt.whoId = con.Id;
        //evt.Oasis_Event_Purpose__c = 'Networking';
        insert evt;
        
        evt.StartDateTime = system.now();
        update evt;
        
    }
}