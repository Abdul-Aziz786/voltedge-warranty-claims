/**
 * Keeps work orders in step with their claim (after insert/update of Claim__c):
 *  - claim becomes Assigned and has no open work order -> create one, Unassigned, for the center's dispatcher
 *  - claim moves to another service center            -> its open work orders lose the technician and go back to Unassigned
 * One query and at most two DML statements per call.
 */
public inherited sharing class WorkOrderService {
  public static final Set<String> CLOSED_STATUSES = new Set<String>{
    'Completed',
    'Cancelled'
  };

  public static void syncWithClaims(
    List<Claim__c> claims,
    Map<Id, Claim__c> oldClaims
  ) {
    Set<Id> newlyAssigned = new Set<Id>();
    Set<Id> movedCenter = new Set<Id>();
    for (Claim__c c : claims) {
      Claim__c old = oldClaims?.get(c.Id);
      if (
        c.Status__c == 'Assigned' &&
        (old == null ||
        old.Status__c != 'Assigned')
      ) {
        newlyAssigned.add(c.Id);
      }
      if (
        old != null &&
        old.Service_Center__c != null &&
        c.Service_Center__c != old.Service_Center__c
      ) {
        movedCenter.add(c.Id);
      }
    }
    if (newlyAssigned.isEmpty() && movedCenter.isEmpty()) {
      return;
    }

    Set<Id> claimIds = new Set<Id>(newlyAssigned);
    claimIds.addAll(movedCenter);
    // System mode: whoever edits the claim (agent, integration, batch) may not see or own its work orders.
    Set<Id> hasOpenOrder = new Set<Id>();
    List<Work_Order__c> toReset = new List<Work_Order__c>();
    for (Work_Order__c wo : [
      SELECT Id, Claim__c
      FROM Work_Order__c
      WHERE Claim__c IN :claimIds AND Status__c NOT IN :CLOSED_STATUSES
      WITH SYSTEM_MODE
    ]) {
      hasOpenOrder.add(wo.Claim__c);
      if (movedCenter.contains(wo.Claim__c)) {
        toReset.add(
          new Work_Order__c(
            Id = wo.Id,
            Technician__c = null,
            Scheduled_Start__c = null,
            Status__c = 'Unassigned'
          )
        );
      }
    }

    List<Work_Order__c> toCreate = new List<Work_Order__c>();
    for (Id claimId : newlyAssigned) {
      if (!hasOpenOrder.contains(claimId)) {
        toCreate.add(
          new Work_Order__c(Claim__c = claimId, Status__c = 'Unassigned')
        );
      }
    }
    // All-or-nothing on purpose: a claim must not end up Assigned without its work order.
    update as system toReset;
    insert as system toCreate;
  }
}
