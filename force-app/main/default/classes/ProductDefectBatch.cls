/**
 * Nightly defect detection: failure rate per product model and manufacturing batch -> Quality_Alert__c, and
 * Quality_Alert_Raised__e for each new alert. Written by Claude at the owner's request; contract ProductDefectBatchTest.
 * Schedule once per org: scheduleNightly() (scripts/apex/schedule-jobs.apex does it).
 *
 *   units   = assets of a Product2 with a Manufacturing_Batch__c
 *   failing = those units with at least one real failure claim (not rejected as Duplicate, Invalid Serial or Excluded
 *             Fault; Out of Warranty still counts: the unit failed). A unit counts once however many claims it has.
 *   rate    = failing / units * 100, judged only from App_Setting Defect_Min_Units__c units up.
 * Rate >= Defect_Rate_Threshold__c: refresh the Open/Investigating alert for that product + batch, or open a new one
 * and publish the event. Counts build up across chunks (Database.Stateful) and are written once, in finish().
 */
public inherited sharing class ProductDefectBatch implements Database.Batchable<SObject>, Database.Stateful, Schedulable {
  public static final String JOB_NAME = 'Product Defect Detection (nightly)';
  private static final Set<String> NOT_FAILURES = new Set<String>{
    'Duplicate',
    'Invalid Serial',
    'Excluded Fault'
  };
  private static final Set<String> ACTIVE_ALERT = new Set<String>{
    'Open',
    'Investigating'
  };

  /** Events published by this transaction's finish(); the tests read it. */
  @TestVisible
  private static List<Quality_Alert_Raised__e> publishedAlerts = new List<Quality_Alert_Raised__e>();

  // Key: Product2Id (18 chars) + '|' + Manufacturing_Batch__c. The Id has a fixed length, so a '|' in a batch is safe.
  private Map<String, Integer> unitsByKey = new Map<String, Integer>();
  private Map<String, Integer> failingByKey = new Map<String, Integer>();

  public static Id scheduleNightly() {
    return System.schedule(JOB_NAME, '0 0 2 * * ?', new ProductDefectBatch());
  }

  public void execute(SchedulableContext ctx) {
    Database.executeBatch(this, 200);
  }

  public Database.QueryLocator start(Database.BatchableContext ctx) {
    // System mode: the counts must cover every asset and claim, whoever scheduled the job.
    return Database.getQueryLocator(
      [
        SELECT
          Id,
          Product2Id,
          Manufacturing_Batch__c,
          (
            SELECT Id
            FROM Claims__r
            WHERE
              Rejection_Reason__c = NULL
              OR Rejection_Reason__c NOT IN :NOT_FAILURES
            LIMIT 1
          )
        FROM Asset
        WHERE Product2Id != NULL AND Manufacturing_Batch__c != NULL
        WITH SYSTEM_MODE
      ]
    );
  }

  public void execute(Database.BatchableContext ctx, List<Asset> scope) {
    for (Asset a : scope) {
      String key =
        String.valueOf(a.Product2Id) +
        '|' +
        a.Manufacturing_Batch__c;
      unitsByKey.put(key, (unitsByKey.get(key) ?? 0) + 1);
      if (!a.Claims__r.isEmpty()) {
        failingByKey.put(key, (failingByKey.get(key) ?? 0) + 1);
      }
    }
  }

  public void finish(Database.BatchableContext ctx) {
    App_Setting__mdt settings = App_Setting__mdt.getInstance('Default');
    if (settings?.Defect_Rate_Threshold__c == null) {
      return; // no threshold configured: nothing to judge against
    }
    Decimal minUnits = settings.Defect_Min_Units__c ?? 1;

    Map<String, Decimal> rateByKey = new Map<String, Decimal>();
    Set<Id> products = new Set<Id>();
    Set<String> batches = new Set<String>();
    for (String key : unitsByKey.keySet()) {
      Integer units = unitsByKey.get(key);
      if (units < minUnits) {
        continue;
      }
      Decimal rate = (Decimal.valueOf(failingByKey.get(key) ?? 0) /
        units *
        100)
        .setScale(2);
      if (rate >= settings.Defect_Rate_Threshold__c) {
        rateByKey.put(key, rate);
        products.add(key.left(18));
        batches.add(key.substring(19));
      }
    }
    if (rateByKey.isEmpty()) {
      return;
    }

    Map<String, Quality_Alert__c> activeByKey = new Map<String, Quality_Alert__c>();
    for (Quality_Alert__c qa : [
      SELECT Id, Product__c, Manufacturing_Batch__c
      FROM Quality_Alert__c
      WHERE
        Product__c IN :products
        AND Manufacturing_Batch__c IN :batches
        AND Status__c IN :ACTIVE_ALERT
      WITH SYSTEM_MODE
    ]) {
      activeByKey.put(
        String.valueOf(qa.Product__c) + '|' + qa.Manufacturing_Batch__c,
        qa
      );
    }

    List<Quality_Alert__c> refreshed = new List<Quality_Alert__c>();
    List<Quality_Alert__c> opened = new List<Quality_Alert__c>();
    for (String key : rateByKey.keySet()) {
      Quality_Alert__c qa = activeByKey.get(key) ??
        new Quality_Alert__c(
          Product__c = key.left(18),
          Manufacturing_Batch__c = key.substring(19),
          Status__c = 'Open'
        );
      qa.Unit_Count__c = unitsByKey.get(key);
      qa.Claim_Count__c = failingByKey.get(key) ?? 0;
      qa.Failure_Rate__c = rateByKey.get(key);
      qa.Last_Evaluated__c = Date.today();
      (qa.Id == null ? opened : refreshed).add(qa);
    }
    update as system refreshed;
    insert as system opened;

    List<Quality_Alert_Raised__e> events = new List<Quality_Alert_Raised__e>();
    for (Quality_Alert__c qa : opened) {
      events.add(
        new Quality_Alert_Raised__e(
          Alert_Id__c = qa.Id,
          Product_Id__c = qa.Product__c,
          Manufacturing_Batch__c = qa.Manufacturing_Batch__c,
          Failure_Rate__c = qa.Failure_Rate__c
        )
      );
    }
    if (!events.isEmpty()) {
      publishedAlerts.addAll(events);
      ErrorLogger.log(
        'ProductDefectBatch',
        'finish',
        EventBus.publish(events),
        events
      );
    }
  }
}
