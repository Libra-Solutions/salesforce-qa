// Temporary - keeps converted leads on the CashTrax account until One Customer goes live.
// Kept separate from LeadTrigger because that trigger is disabled via Trigger_Settings__mdt.
trigger XVA_LeadConvertTrigger on Lead (after update) {
    XVA_LeadConvertCashTraxRedirect.redirectConvertedLeads(Trigger.new, Trigger.oldMap);
}