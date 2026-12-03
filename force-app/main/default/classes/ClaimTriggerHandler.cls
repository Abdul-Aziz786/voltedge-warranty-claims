public inherited sharing class ClaimTriggerHandler extends TriggerHandler {
  protected override void beforeInsert(List<SObject> newRecords) {
    List<Claim__c> claims = (List<Claim__c>) newRecords;
    ClaimEligibilityService.evaluate(claims);
    onApproved(newlyApproved(claims, null));
  }

  protected override void beforeUpdate(
    Map<Id, SObject> newRecords,
    Map<Id, SObject> oldRecords
  ) {
    // Covers a reviewer approving a "Needs Review" claim, and claims put back in the queue.
    onApproved(
      newlyApproved(
        (List<Claim__c>) newRecords.values(),
        (Map<Id, Claim__c>) oldRecords
      )
    );
  }

  protected override void afterInsert(Map<Id, SObject> newRecords) {
    WorkOrderService.syncWithClaims((List<Claim__c>) newRecords.values(), null);
    ClaimSharingService.syncShares((List<Claim__c>) newRecords.values(), null);
  }

  protected override void afterUpdate(
    Map<Id, SObject> newRecords,
    Map<Id, SObject> oldRecords
  ) {
    WorkOrderService.syncWithClaims(
      (List<Claim__c>) newRecords.values(),
      (Map<Id, Claim__c>) oldRecords
    );
    ClaimSharingService.syncShares(
      (List<Claim__c>) newRecords.values(),
      (Map<Id, Claim__c>) oldRecords
    );
  }

  private static List<Claim__c> newlyApproved(
    List<Claim__c> claims,
    Map<Id, Claim__c> oldClaims
  ) {
    List<Claim__c> approved = new List<Claim__c>();
    for (Claim__c c : claims) {
      if (
        c.Status__c == 'Approved' &&
        (oldClaims == null ||
        oldClaims.get(c.Id).Status__c != 'Approved')
      ) {
        approved.add(c);
      }
    }
    return approved;
  }

  private static void onApproved(List<Claim__c> claims) {
    if (claims.isEmpty()) {
      return;
    }
    ClaimSlaService.setDueDates(claims);
    ClaimAssignmentService.assign(claims);
  }
}
