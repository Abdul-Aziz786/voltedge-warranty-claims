@IsTest
private class ClaimAssignmentServiceTest {
  private static final String SHARED_PIN = '600017';

  @TestSetup
  static void setup() {
    Account big = TestDataFactory.serviceCenter('South');
    big.Name = 'Big';
    big.Max_Open_Work_Orders__c = 5;
    Account small = TestDataFactory.serviceCenter('South');
    small.Name = 'Small';
    small.Max_Open_Work_Orders__c = 2;
    Account inactive = TestDataFactory.serviceCenter('South');
    inactive.Name = 'Inactive';
    inactive.Max_Open_Work_Orders__c = 100;
    inactive.Active_Partner__c = false;
    insert new List<Account>{ big, small, inactive };
    insert new List<Service_Area__c>{
      new Service_Area__c(
        Service_Center__c = big.Id,
        Postal_Code__c = SHARED_PIN
      ),
      new Service_Area__c(
        Service_Center__c = small.Id,
        Postal_Code__c = SHARED_PIN
      ),
      new Service_Area__c(
        Service_Center__c = inactive.Id,
        Postal_Code__c = SHARED_PIN
      )
    };
    insert TestDataFactory.customer();
    insert TestDataFactory.product('AC');
  }

  private static Id centerId(String name) {
    return [SELECT Id FROM Account WHERE Name = :name].Id;
  }

  /** Inserts n claims, each on its own in-warranty asset (so none is a duplicate). */
  private static List<Claim__c> insertClaims(
    Integer n,
    String postalCode,
    Date purchaseDate
  ) {
    Id customerId = [
      SELECT Id
      FROM Account
      WHERE IsPersonAccount = TRUE
      LIMIT 1
    ]
    .Id;
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < n; i++) {
      assets.add(TestDataFactory.asset(customerId, productId, purchaseDate));
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Asset a : assets) {
      Claim__c c = TestDataFactory.claim(customerId, a.Id);
      c.Postal_Code__c = postalCode;
      claims.add(c);
    }
    insert claims;
    return claims;
  }

  private static List<Claim__c> reload(List<Claim__c> claims) {
    return [
      SELECT Status__c, Service_Center__c, SLA_Due__c
      FROM Claim__c
      WHERE Id IN :claims
      ORDER BY Name
    ];
  }

  @IsTest
  static void assign_firstClaim_goesToLargerActiveCenterOnTie() {
    Claim__c c = reload(insertClaims(1, SHARED_PIN, Date.today()))[0];
    Assert.areEqual(
      'Assigned',
      c.Status__c,
      'Approved claim should be assigned'
    );
    Assert.areEqual(
      centerId('Big'),
      c.Service_Center__c,
      'Tie on load ratio goes to the larger center, never the inactive one'
    );
    Assert.isNotNull(c.SLA_Due__c, 'SLA due date set on approval');
  }

  @IsTest
  static void assign_untilCapacityFull_thenLeavesUnassigned() {
    List<Claim__c> first = reload(insertClaims(7, SHARED_PIN, Date.today()));
    Map<Id, Integer> perCenter = new Map<Id, Integer>{
      centerId('Big') => 0,
      centerId('Small') => 0
    };
    for (Claim__c c : first) {
      perCenter.put(
        c.Service_Center__c,
        perCenter.get(c.Service_Center__c) + 1
      );
    }
    Assert.areEqual(
      5,
      perCenter.get(centerId('Big')),
      'Big filled to its capacity of 5'
    );
    Assert.areEqual(
      2,
      perCenter.get(centerId('Small')),
      'Small filled to its capacity of 2'
    );

    // Separate insert: load now comes from the aggregate query, not memory.
    Claim__c overflow = reload(insertClaims(1, SHARED_PIN, Date.today()))[0];
    Assert.areEqual(
      'Approved',
      overflow.Status__c,
      'No capacity left: stays Approved'
    );
    Assert.isNull(overflow.Service_Center__c, 'No capacity left: unassigned');
  }

  @IsTest
  static void assign_postalCodeNotCovered_staysApprovedWithSla() {
    Claim__c c = reload(insertClaims(1, '999999', Date.today()))[0];
    Assert.areEqual('Approved', c.Status__c, 'Uncovered area stays Approved');
    Assert.isNull(c.Service_Center__c, 'Uncovered area is not assigned');
    Assert.isNotNull(c.SLA_Due__c, 'SLA still applies');
  }

  @IsTest
  static void assign_rejectedClaim_notAssignedNoSla() {
    Claim__c c = reload(
      insertClaims(1, SHARED_PIN, Date.today().addYears(-5))
    )[0];
    Assert.areEqual('Rejected', c.Status__c, 'Expired warranty rejected');
    Assert.isNull(c.Service_Center__c, 'Rejected claim not assigned');
    Assert.isNull(c.SLA_Due__c, 'Rejected claim has no SLA');
  }

  @IsTest
  static void assign_needsReviewThenApproved_assignedOnUpdate() {
    List<Claim__c> claims = insertClaims(1, SHARED_PIN, null); // no purchase date -> Needs Review
    Claim__c c = reload(claims)[0];
    Assert.areEqual('Needs Review', c.Status__c, 'Precondition');

    c.Status__c = 'Approved';
    update c;
    c = reload(claims)[0];
    Assert.areEqual(
      'Assigned',
      c.Status__c,
      'Assigned after reviewer approval'
    );
    Assert.isNotNull(c.SLA_Due__c, 'SLA starts at approval');
  }

  @IsTest
  static void sla_highPriority_dueIn24Hours() {
    Id customerId = [
      SELECT Id
      FROM Account
      WHERE IsPersonAccount = TRUE
      LIMIT 1
    ]
    .Id;
    Asset a = TestDataFactory.asset(
      customerId,
      [SELECT Id FROM Product2 LIMIT 1].Id,
      Date.today()
    );
    insert a;
    Claim__c c = TestDataFactory.claim(customerId, a.Id);
    c.Priority__c = 'High';
    Decimal hours = SLA_Setting__mdt.getInstance('High').Resolution_Hours__c;
    Datetime before = Datetime.now();
    insert c;
    Datetime due = [SELECT SLA_Due__c FROM Claim__c WHERE Id = :c.Id]
    .SLA_Due__c;
    Long minutes = (due.getTime() - before.getTime()) / 60000;
    Assert.isTrue(
      Math.abs(minutes - hours * 60) <= 1,
      'Due ' + hours + 'h after approval, got ' + minutes + ' minutes'
    );
  }

  @IsTest
  static void reassign_centerDeactivated_claimsLeaveCenterSlaKept() {
    List<Claim__c> claims = reload(insertClaims(3, SHARED_PIN, Date.today())); // Big, Small, Big
    Map<Id, Datetime> dueBefore = new Map<Id, Datetime>();
    for (Claim__c c : claims) {
      dueBefore.put(c.Id, c.SLA_Due__c);
    }

    Test.startTest();
    update new Account(Id = centerId('Big'), Active_Partner__c = false);
    Test.stopTest(); // runs the queueable

    Integer movedToSmall = 0;
    for (Claim__c c : reload(claims)) {
      Assert.areNotEqual(
        centerId('Big'),
        c.Service_Center__c,
        'No claim may stay on a deactivated center'
      );
      Assert.areEqual(
        dueBefore.get(c.Id),
        c.SLA_Due__c,
        'Reassignment must not reset the SLA'
      );
      if (c.Service_Center__c == centerId('Small')) {
        movedToSmall++;
      } else {
        Assert.areEqual(
          'Approved',
          c.Status__c,
          'Claims with no capacity return to the queue'
        );
      }
    }
    Assert.areEqual(
      2,
      movedToSmall,
      'Small had capacity for exactly two claims'
    );
  }

  @IsTest
  static void reassign_fullChunk_processesOnlyChunkSize() {
    insertClaims(2, SHARED_PIN, Date.today()); // Big, Small
    TriggerHandler.bypass('AccountTriggerHandler'); // deactivate without auto-enqueue; we run one job ourselves
    update new List<Account>{
      new Account(Id = centerId('Big'), Active_Partner__c = false),
      new Account(Id = centerId('Small'), Active_Partner__c = false)
    };
    ClaimReassignmentQueueable.chunkSize = 1;
    Test.startTest();
    System.enqueueJob(
      new ClaimReassignmentQueueable(
        new Set<Id>{ centerId('Big'), centerId('Small') },
        1
      )
    );
    Test.stopTest();
    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM Claim__c
        WHERE Status__c = 'Approved' AND Service_Center__c = NULL
      ],
      'One chunk processed per run'
    );
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Claim__c WHERE Status__c = 'Assigned'],
      'Second claim waits for the next chained run'
    );
  }

  @IsTest
  static void reassign_chainAtMaxDepth_stopsAndLogs() {
    insertClaims(2, SHARED_PIN, Date.today()); // Big, Small
    TriggerHandler.bypass('AccountTriggerHandler');
    update new List<Account>{
      new Account(Id = centerId('Big'), Active_Partner__c = false),
      new Account(Id = centerId('Small'), Active_Partner__c = false)
    };
    ClaimReassignmentQueueable.chunkSize = 1;
    Test.startTest();
    System.enqueueJob(
      new ClaimReassignmentQueueable(
        new Set<Id>{ centerId('Big'), centerId('Small') },
        50
      )
    );
    Test.stopTest();
    Test.getEventBus().deliver();
    List<Error_Log__c> logs = [
      SELECT Message__c
      FROM Error_Log__c
      WHERE Class__c = 'ClaimReassignmentQueueable'
    ];
    Assert.areEqual(1, logs.size(), 'A runaway chain is stopped and reported');
    Assert.isTrue(
      logs[0].Message__c.contains('Stopped after 50 chained runs'),
      logs[0].Message__c
    );
  }

  @IsTest
  static void assign_bulk200_allAssignedWithFixedQueries() {
    Account bulkCenter = TestDataFactory.serviceCenter('West');
    bulkCenter.Max_Open_Work_Orders__c = 500;
    insert bulkCenter;
    insert new Service_Area__c(
      Service_Center__c = bulkCenter.Id,
      Postal_Code__c = '400001'
    );
    Id customerId = [
      SELECT Id
      FROM Account
      WHERE IsPersonAccount = TRUE
      LIMIT 1
    ]
    .Id;
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < 200; i++) {
      assets.add(TestDataFactory.asset(customerId, productId, Date.today()));
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Asset a : assets) {
      Claim__c c = TestDataFactory.claim(customerId, a.Id);
      c.Postal_Code__c = '400001';
      claims.add(c);
    }

    Test.startTest();
    insert claims;
    Integer queries = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Claim__c WHERE Service_Center__c = :bulkCenter.Id],
      'All 200 assigned'
    );
    Assert.isTrue(
      queries <= 11,
      'Eligibility (2) + assignment (2) + work orders (1) + sharing (2) + notifications (4) must use fixed queries, used: ' +
      queries
    );
  }
}
