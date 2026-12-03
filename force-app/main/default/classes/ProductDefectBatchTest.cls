/**
 * Contract for ProductDefectBatch (owner-written). Failure rate per product model and manufacturing batch:
 *   units   = registered assets of that Product2 with that Manufacturing_Batch__c
 *   failing = units with at least one claim that is a real failure (not rejected as Duplicate, Invalid Serial or
 *             Excluded Fault; Out of Warranty still counts: the unit failed)
 *   rate    = failing / units * 100, judged only when units >= App_Setting Defect_Min_Units__c
 * Rate >= Defect_Rate_Threshold__c: update the open (Open/Investigating) alert for that product and batch, or open a new
 * one and publish Quality_Alert_Raised__e. Scope is Asset; counts are kept across chunks (Database.Stateful) and written in
 * finish().
 */
@IsTest
@SuppressWarnings(
  'PMD.AvoidNonRestrictiveQueries'
) // reads the test's own data; test isolation keeps it small
private class ProductDefectBatchTest {
  private static final App_Setting__mdt SETTINGS = App_Setting__mdt.getInstance(
    'Default'
  );
  private static final Integer MIN_UNITS = SETTINGS.Defect_Min_Units__c.intValue();
  private static final Decimal THRESHOLD = SETTINGS.Defect_Rate_Threshold__c;

  @TestSetup
  static void setup() {
    insert TestDataFactory.customer();
    insert new List<Product2>{
      TestDataFactory.product('AC'),
      TestDataFactory.product('Washer')
    };
  }

  private static Id product(String family) {
    return [SELECT Id FROM Product2 WHERE Family = :family].Id;
  }

  /** `total` units of a product batch; the first `failing` get one claim each. Returns the units. */
  private static List<Asset> units(
    String family,
    String batch,
    Integer total,
    Integer failing,
    Date purchased
  ) {
    Id customerId = [SELECT Id FROM Account WHERE IsPersonAccount = TRUE].Id;
    Id productId = product(family);
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < total; i++) {
      Asset a = TestDataFactory.asset(customerId, productId, purchased);
      a.Manufacturing_Batch__c = batch;
      assets.add(a);
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Integer i = 0; i < failing; i++) {
      claims.add(TestDataFactory.claim(customerId, assets[i].Id));
    }
    insert claims;
    return assets;
  }

  private static List<Asset> units(
    String family,
    String batch,
    Integer total,
    Integer failing
  ) {
    return units(family, batch, total, failing, Date.today());
  }

  /** Smallest failing count that reaches the threshold for `total` units. */
  private static Integer failingAtThreshold(Integer total) {
    return (Integer) Math.ceil(total * THRESHOLD / 100);
  }

  private static void runBatch() {
    Test.startTest();
    Database.executeBatch(new ProductDefectBatch(), 2000); // tests run one execute(): keep every asset in it
    Test.stopTest();
  }

  /** Runs the batch in this transaction, `chunkSize` assets per execute(), to prove state carries across chunks. */
  private static void runInChunks(Integer chunkSize) {
    ProductDefectBatch batch = new ProductDefectBatch();
    Database.QueryLocatorIterator it = batch.start(null).iterator();
    List<Asset> chunk = new List<Asset>();
    while (it.hasNext()) {
      chunk.add((Asset) it.next());
      if (chunk.size() == chunkSize) {
        batch.execute(null, chunk);
        chunk = new List<Asset>();
      }
    }
    if (!chunk.isEmpty()) {
      batch.execute(null, chunk);
    }
    batch.finish(null);
  }

  private static List<Quality_Alert__c> alerts() {
    return [
      SELECT
        Product__r.Family,
        Manufacturing_Batch__c,
        Unit_Count__c,
        Claim_Count__c,
        Failure_Rate__c,
        Status__c,
        Last_Evaluated__c
      FROM Quality_Alert__c
      ORDER BY CreatedDate, Name
    ];
  }

  @IsTest
  static void atThreshold_opensAlertWithCounts() {
    Integer failing = failingAtThreshold(MIN_UNITS);
    units('AC', 'B-OVER', MIN_UNITS, failing);
    runBatch();

    List<Quality_Alert__c> alerts = alerts();
    Assert.areEqual(1, alerts.size(), 'One alert for the failing batch');
    Quality_Alert__c a = alerts[0];
    Assert.areEqual('AC', a.Product__r.Family, 'Product');
    Assert.areEqual('B-OVER', a.Manufacturing_Batch__c, 'Batch');
    Assert.areEqual('Open', a.Status__c, 'New alerts are Open');
    Assert.areEqual(MIN_UNITS, a.Unit_Count__c, 'Units');
    Assert.areEqual(failing, a.Claim_Count__c, 'Failing units');
    Assert.areEqual(
      (Decimal.valueOf(failing) / MIN_UNITS * 100).setScale(2),
      a.Failure_Rate__c,
      'Rate in percent'
    );
    Assert.areEqual(Date.today(), a.Last_Evaluated__c, 'Evaluated tonight');
  }

  @IsTest
  static void underThreshold_noAlert() {
    units('AC', 'B-OK', MIN_UNITS * 2, failingAtThreshold(MIN_UNITS * 2) - 1);
    runBatch();
    Assert.areEqual(0, alerts().size(), 'Below the threshold');
  }

  @IsTest
  static void fewerUnitsThanMinimum_noAlert() {
    units('AC', 'B-SMALL', MIN_UNITS - 1, MIN_UNITS - 1);
    runBatch();
    Assert.areEqual(
      0,
      alerts().size(),
      'Every unit failed, but too few to judge'
    );
  }

  @IsTest
  static void sameBatchNameOnTwoProducts_judgedSeparately() {
    units('AC', 'B-SHARED', MIN_UNITS, failingAtThreshold(MIN_UNITS));
    units('Washer', 'B-SHARED', MIN_UNITS, 0);
    runBatch();
    List<Quality_Alert__c> alerts = alerts();
    Assert.areEqual(1, alerts.size(), 'Only the failing product');
    Assert.areEqual('AC', alerts[0].Product__r.Family, 'AC, not Washer');
  }

  @IsTest
  static void nonFailureClaims_andRepeatClaims_notCounted() {
    // One real failure in 2 x MIN_UNITS stays under the threshold, unless the batch also counts
    // the second claim on that unit or the rejected non-failures below.
    Integer total = MIN_UNITS * 2;
    Assert.isTrue(
      failingAtThreshold(total) > 1 && failingAtThreshold(total) <= 4,
      'Scenario needs 2-4 failures to cross the threshold'
    );
    List<Asset> assets = units('AC', 'B-NOISE', total, 3);
    Id customerId = [SELECT Id FROM Account WHERE IsPersonAccount = TRUE].Id;
    insert TestDataFactory.claim(customerId, assets[0].Id); // repeat claim on the failing unit
    Set<Id> otherUnits = new Set<Id>{ assets[1].Id, assets[2].Id };
    List<Claim__c> notFailures = [
      SELECT Id
      FROM Claim__c
      WHERE Asset__c IN :otherUnits
    ];
    notFailures[0].Status__c = 'Rejected';
    notFailures[0].Rejection_Reason__c = 'Invalid Serial';
    notFailures[1].Status__c = 'Rejected';
    notFailures[1].Rejection_Reason__c = 'Excluded Fault';
    update notFailures;
    runBatch();
    Assert.areEqual(0, alerts().size(), 'Only 1 unit really failed');
  }

  @IsTest
  static void outOfWarrantyFailures_stillCount() {
    units(
      'AC',
      'B-OLD',
      MIN_UNITS,
      failingAtThreshold(MIN_UNITS),
      Date.today().addYears(-10)
    );
    Assert.areEqual(
      'Out of Warranty',
      [SELECT Rejection_Reason__c FROM Claim__c LIMIT 1].Rejection_Reason__c,
      'Setup: claims rejected for warranty, but the units did fail'
    );
    runBatch();
    Assert.areEqual(1, alerts().size(), 'Out of warranty is still a failure');
  }

  @IsTest
  static void newAlert_publishesOneEvent_acrossChunks() {
    Integer failing = failingAtThreshold(MIN_UNITS);
    units('AC', 'B-CHUNKS', MIN_UNITS, failing);
    runInChunks(7); // units and failures spread over several execute() calls

    List<Quality_Alert__c> alerts = alerts();
    Assert.areEqual(1, alerts.size(), 'Counts carried across chunks');
    Assert.areEqual(MIN_UNITS, alerts[0].Unit_Count__c, 'All units counted');
    Assert.areEqual(1, ProductDefectBatch.publishedAlerts.size(), 'One event');
    Quality_Alert_Raised__e e = ProductDefectBatch.publishedAlerts[0];
    Assert.areEqual(
      [SELECT Id FROM Quality_Alert__c].Id,
      e.Alert_Id__c,
      'Event points at the alert'
    );
    Assert.areEqual('B-CHUNKS', e.Manufacturing_Batch__c, 'Event batch');
    Assert.areEqual(product('AC'), e.Product_Id__c, 'Event product');
    Assert.areEqual(alerts[0].Failure_Rate__c, e.Failure_Rate__c, 'Rate');
  }

  @IsTest
  static void openAlertExists_updatedNotDuplicated_noEvent() {
    Integer failing = failingAtThreshold(MIN_UNITS);
    units('AC', 'B-KNOWN', MIN_UNITS, failing);
    insert new Quality_Alert__c(
      Product__c = product('AC'),
      Manufacturing_Batch__c = 'B-KNOWN',
      Status__c = 'Investigating',
      Claim_Count__c = 1,
      Unit_Count__c = 1,
      Failure_Rate__c = 100,
      Last_Evaluated__c = Date.today().addDays(-1)
    );
    runInChunks(200);

    List<Quality_Alert__c> alerts = alerts();
    Assert.areEqual(1, alerts.size(), 'No second alert');
    Assert.areEqual('Investigating', alerts[0].Status__c, 'Status kept');
    Assert.areEqual(failing, alerts[0].Claim_Count__c, 'Counts refreshed');
    Assert.areEqual(MIN_UNITS, alerts[0].Unit_Count__c, 'Units refreshed');
    Assert.areEqual(Date.today(), alerts[0].Last_Evaluated__c, 'Re-evaluated');
    Assert.areEqual(
      0,
      ProductDefectBatch.publishedAlerts.size(),
      'Quality team already knows'
    );
  }

  @IsTest
  static void closedAlert_stillFailing_opensNewAlert() {
    units('AC', 'B-AGAIN', MIN_UNITS, failingAtThreshold(MIN_UNITS));
    insert new Quality_Alert__c(
      Product__c = product('AC'),
      Manufacturing_Batch__c = 'B-AGAIN',
      Status__c = 'Closed'
    );
    runInChunks(200);
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Quality_Alert__c WHERE Status__c = 'Open'],
      'The problem came back'
    );
    Assert.areEqual(1, ProductDefectBatch.publishedAlerts.size(), 'Announced');
  }

  @IsTest
  static void bulk_manyBatches_eachJudgedOnItsOwn() {
    // 10 product batches of MIN_UNITS units (200+ assets); the even ones fail. One insert each for assets and claims.
    Id customerId = [SELECT Id FROM Account WHERE IsPersonAccount = TRUE].Id;
    Id washer = product('Washer');
    List<Asset> assets = new List<Asset>();
    for (Integer b = 0; b < 10; b++) {
      for (Integer i = 0; i < MIN_UNITS; i++) {
        Asset a = TestDataFactory.asset(customerId, washer, Date.today());
        a.Manufacturing_Batch__c = 'B-BULK-' + b;
        assets.add(a);
      }
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Integer b = 0; b < 10; b += 2) {
      for (Integer i = 0; i < failingAtThreshold(MIN_UNITS); i++) {
        claims.add(
          TestDataFactory.claim(customerId, assets[b * MIN_UNITS + i].Id)
        );
      }
    }
    insert claims;
    runInChunks(200);
    Assert.areEqual(5, alerts().size(), 'One alert per failing batch');
    Assert.areEqual(5, ProductDefectBatch.publishedAlerts.size(), '5 events');
  }

  @IsTest
  static void scheduleNightly_runsAt2am() {
    // Tests see the org's scheduled jobs; abort the real one (rolled back with the test).
    for (CronTrigger existing : [
      SELECT Id
      FROM CronTrigger
      WHERE CronJobDetail.Name = :ProductDefectBatch.JOB_NAME
    ]) {
      System.abortJob(existing.Id);
    }
    Id jobId = ProductDefectBatch.scheduleNightly();
    CronTrigger ct = [
      SELECT CronExpression, CronJobDetail.Name
      FROM CronTrigger
      WHERE Id = :jobId
    ];
    Assert.areEqual('0 0 2 * * ?', ct.CronExpression, 'Nightly at 2:00');
    Assert.areEqual(ProductDefectBatch.JOB_NAME, ct.CronJobDetail.Name, 'Name');
  }
}
