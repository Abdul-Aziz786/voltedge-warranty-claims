public inherited sharing class ClaimTriggerHandler extends TriggerHandler {
    protected override void beforeInsert(List<SObject> newRecords) {
        ClaimEligibilityService.evaluate((List<Claim__c>) newRecords);
    }
}
