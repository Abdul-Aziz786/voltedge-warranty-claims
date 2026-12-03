public inherited sharing class ClaimTriggerHandler extends TriggerHandler {
  private static final Set<String> PORTAL_USER_TYPES = new Set<String>{
    'CspLitePortal',
    'PowerCustomerSuccess',
    'CustomerSuccess',
    'PowerPartner'
  };

  protected override void beforeInsert(List<SObject> newRecords) {
    List<Claim__c> claims = (List<Claim__c>) newRecords;
    ownPortalClaimsByIntakeQueue(claims);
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
    ClaimNotificationService.notify((List<Claim__c>) newRecords.values(), null);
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
    ClaimNotificationService.notify(
      (List<Claim__c>) newRecords.values(),
      (Map<Id, Claim__c>) oldRecords
    );
  }

  // A claim raised in the portal would be owned by the customer, a high-volume portal user. Records with such an owner
  // can't take Apex sharing: the center's Claim__Share fails with INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY, whoever
  // inserts it. So the support team's queue owns them; the customer keeps access through the sharing set.
  private static void ownPortalClaimsByIntakeQueue(List<Claim__c> claims) {
    if (!PORTAL_USER_TYPES.contains(UserInfo.getUserType())) {
      return;
    }
    Id intakeQueue = [
      SELECT Id
      FROM Group
      WHERE Type = 'Queue' AND DeveloperName = 'Claim_Intake'
      WITH SYSTEM_MODE
    ]
    .Id;
    for (Claim__c c : claims) {
      c.OwnerId = intakeQueue;
    }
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
