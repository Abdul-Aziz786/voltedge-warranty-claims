/**
 * Nightly repair of claim sharing: ClaimSharingService.recalculate() over every claim, so each one is shared with its
 * current center's partner users and nobody else. Fixes claims assigned before the center had partner users, share
 * requests that failed, and shares removed by hand. Claims that are already right are not touched.
 * Schedule once per org: scheduleNightly() (scripts/apex/schedule-jobs.apex does it). Run now:
 * scripts/apex/recalc-claim-shares.apex.
 */
public inherited sharing class ClaimShareRecalcBatch implements Database.Batchable<SObject>, Schedulable {
  public static final String JOB_NAME = 'Claim Share Recalculation (nightly)';

  public static Id scheduleNightly() {
    // 3:00, after the defect batch at 2:00
    return System.schedule(
      JOB_NAME,
      '0 0 3 * * ?',
      new ClaimShareRecalcBatch()
    );
  }

  public void execute(SchedulableContext ctx) {
    Database.executeBatch(this, 200);
  }

  @SuppressWarnings(
    'PMD.AvoidNonRestrictiveQueries'
  ) // every claim, by design; a QueryLocator streams them
  public Database.QueryLocator start(Database.BatchableContext ctx) {
    // Claims without a center too: a share left on one of those must go.
    return Database.getQueryLocator(
      [SELECT Id, Service_Center__c FROM Claim__c WITH SYSTEM_MODE]
    );
  }

  public void execute(Database.BatchableContext ctx, List<Claim__c> scope) {
    ClaimSharingService.recalculate(scope);
  }

  @SuppressWarnings('PMD.EmptyStatementBlock')
  public void finish(Database.BatchableContext ctx) {
    // Nothing to do; failures are already in Error_Log__c.
  }
}
