@IsTest
@SuppressWarnings(
  'PMD.AvoidNonRestrictiveQueries'
) // reads the test's own data; test isolation keeps it small
private class ClaimSlaEscalationBatchTest {
  @TestSetup
  static void setup() {
    Account customer = TestDataFactory.customer();
    insert customer;
    Product2 p = TestDataFactory.product('Washer');
    insert p;
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < 4; i++) {
      assets.add(TestDataFactory.asset(customer.Id, p.Id, Date.today()));
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Integer i = 0; i < 4; i++) {
      Claim__c c = TestDataFactory.claim(customer.Id, assets[i].Id);
      c.Description__c = new List<String>{
        'overdue',
        'resolved',
        'future',
        'escalated'
      }[i];
      claims.add(c);
    }
    insert claims;

    Datetime past = Datetime.now().addHours(-1);
    for (Claim__c c : claims) {
      c.SLA_Due__c = c.Description__c == 'future'
        ? Datetime.now().addHours(5)
        : past;
      c.Status__c = c.Description__c == 'resolved' ? 'Resolved' : c.Status__c;
      c.Escalated__c = c.Description__c == 'escalated';
    }
    update claims;
  }

  private static Map<String, Boolean> escalatedByCase() {
    Map<String, Boolean> result = new Map<String, Boolean>();
    for (Claim__c c : [SELECT Description__c, Escalated__c FROM Claim__c]) {
      result.put(c.Description__c, c.Escalated__c);
    }
    return result;
  }

  @IsTest
  static void batch_flagsOnlyOverdueUnresolvedClaims() {
    Test.startTest();
    Database.executeBatch(new ClaimSlaEscalationBatch());
    Test.stopTest();

    Map<String, Boolean> escalated = escalatedByCase();
    Assert.isTrue(escalated.get('overdue'), 'Overdue open claim escalated');
    Assert.isFalse(escalated.get('resolved'), 'Resolved claim not escalated');
    Assert.isFalse(escalated.get('future'), 'Claim within SLA not escalated');
    Assert.isTrue(
      escalated.get('escalated'),
      'Already escalated claim stays escalated'
    );
  }

  @IsTest
  static void schedule_hourly_registersJobAndRunsBatch() {
    // Job names are unique org-wide and tests can see real scheduled jobs; abort it here (rolled back after the test).
    for (CronTrigger existing : [
      SELECT Id
      FROM CronTrigger
      WHERE CronJobDetail.Name = :ClaimSlaEscalationBatch.JOB_NAME
    ]) {
      System.abortJob(existing.Id);
    }
    Test.startTest();
    Id jobId = ClaimSlaEscalationBatch.scheduleHourly();
    new ClaimSlaEscalationBatch().execute((SchedulableContext) null);
    Test.stopTest();

    CronTrigger job = [
      SELECT CronExpression, CronJobDetail.Name
      FROM CronTrigger
      WHERE Id = :jobId
    ];
    Assert.areEqual(
      '0 0 * * * ?',
      job.CronExpression,
      'Runs at the top of every hour'
    );
    Assert.areEqual(
      ClaimSlaEscalationBatch.JOB_NAME,
      job.CronJobDetail.Name,
      'Job name'
    );
    Assert.isTrue(
      escalatedByCase().get('overdue'),
      'Scheduled execute starts the batch'
    );
  }

  @IsTest
  static void escalation_emailsDigestToPriorityInbox() {
    ClaimSlaEscalationBatch batch = new ClaimSlaEscalationBatch();
    Database.QueryLocatorIterator it = batch.start(null).iterator();
    List<Claim__c> scope = new List<Claim__c>();
    while (it.hasNext()) {
      scope.add((Claim__c) it.next());
    }
    batch.execute(null, scope); // in this transaction, so the digest list is readable

    Assert.areEqual(
      1,
      ClaimSlaEscalationBatch.sentDigests.size(),
      'One digest for the one inbox'
    );
    Messaging.SingleEmailMessage m = ClaimSlaEscalationBatch.sentDigests[0];
    Assert.areEqual(
      SLA_Setting__mdt.getInstance('Medium').Escalation_Email__c,
      m.getToAddresses()[0],
      'Inbox of the claim priority'
    );
    Assert.areEqual(
      '1 warranty claim(s) breached SLA',
      m.getSubject(),
      'Only the overdue open claim'
    );
    String overdueName;
    for (Claim__c c : [SELECT Name, Description__c FROM Claim__c]) {
      overdueName = c.Description__c == 'overdue' ? c.Name : overdueName;
    }
    Assert.isTrue(m.getPlainTextBody().contains(overdueName), 'Lists it');
  }
}
