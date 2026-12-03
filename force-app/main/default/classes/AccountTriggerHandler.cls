public inherited sharing class AccountTriggerHandler extends TriggerHandler {
    protected override void afterUpdate(Map<Id, SObject> newRecords, Map<Id, SObject> oldRecords) {
        Set<Id> deactivatedCenters = new Set<Id>();
        for (Account a : (List<Account>) newRecords.values()) {
            Account old = (Account) oldRecords.get(a.Id);
            if (old.Active_Partner__c && !a.Active_Partner__c) {
                deactivatedCenters.add(a.Id);
            }
        }
        if (!deactivatedCenters.isEmpty()) {
            // Async: a center can hold hundreds of claims, too many to re-route inside the user's save.
            System.enqueueJob(new ClaimReassignmentQueueable(deactivatedCenters, 1));
        }
    }
}
