/**
 * Moves claims off deactivated service centers. Only claims still in "Assigned" move; work that is
 * "In Repair" stays with the technician already on it. Claims are put back to Approved / unassigned
 * and the Claim trigger re-routes them in one bulk pass (calling the assignment service here as well
 * would route twice and overfill centers). Each run handles one chunk and chains itself for the rest;
 * every processed claim leaves the old center, so the chain always shrinks.
 */
public inherited sharing class ClaimReassignmentQueueable implements Queueable {
  @TestVisible
  private static Integer chunkSize = 200;
  private static final Integer MAX_CHAIN_DEPTH = 50;

  private final Set<Id> centerIds;
  private final Integer depth;

  public class ReassignmentException extends Exception {
  }

  public ClaimReassignmentQueueable(Set<Id> centerIds, Integer depth) {
    this.centerIds = centerIds;
    this.depth = depth;
  }

  public void execute(QueueableContext ctx) {
    System.attachFinalizer(
      new AsyncFailureFinalizer('ClaimReassignmentQueueable')
    );
    List<Claim__c> claims = [
      SELECT Id, Postal_Code__c, Status__c, Service_Center__c
      FROM Claim__c
      WHERE Service_Center__c IN :centerIds AND Status__c = 'Assigned'
      WITH SYSTEM_MODE
      LIMIT :chunkSize
    ];
    for (Claim__c c : claims) {
      c.Service_Center__c = null;
      c.Status__c = 'Approved';
    }
    ErrorLogger.log(
      'ClaimReassignmentQueueable',
      'execute',
      Database.update(claims, false, AccessLevel.SYSTEM_MODE),
      claims
    );

    if (claims.size() < chunkSize) {
      return;
    }
    if (depth >= MAX_CHAIN_DEPTH) {
      ErrorLogger.log(
        'ClaimReassignmentQueueable',
        'execute',
        new ReassignmentException(
          'Stopped after ' +
            depth +
            ' chained runs; claims still on ' +
            centerIds
        ),
        null
      );
    } else if (!Test.isRunningTest()) {
      // Tests cannot chain queueables, so the chain is exercised by asserting a single run.
      System.enqueueJob(new ClaimReassignmentQueueable(centerIds, depth + 1));
    }
  }
}
