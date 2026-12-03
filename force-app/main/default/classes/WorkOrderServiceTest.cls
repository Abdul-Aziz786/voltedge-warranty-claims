@IsTest
private class WorkOrderServiceTest {
  private static final String PIN = '600001';

  @TestSetup
  static void setup() {
    Account north = TestDataFactory.serviceCenter('South');
    north.Name = 'North Chennai';
    north.Max_Open_Work_Orders__c = 500;
    Account south = TestDataFactory.serviceCenter('South');
    south.Name = 'South Chennai';
    south.Max_Open_Work_Orders__c = 500;
    insert new List<Account>{ north, south };
    insert new Service_Area__c(
      Service_Center__c = north.Id,
      Postal_Code__c = PIN
    );
    insert TestDataFactory.technician(north.Id, 'AC');
    insert TestDataFactory.customer();
    insert TestDataFactory.product('AC');
  }

  private static List<Claim__c> insertClaims(Integer n) {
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
      assets.add(TestDataFactory.asset(customerId, productId, Date.today()));
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Asset a : assets) {
      Claim__c c = TestDataFactory.claim(customerId, a.Id);
      c.Postal_Code__c = PIN;
      claims.add(c);
    }
    insert claims;
    return claims;
  }

  private static List<Work_Order__c> workOrders(Id claimId) {
    return [
      SELECT Status__c, Technician__c, Scheduled_Start__c
      FROM Work_Order__c
      WHERE Claim__c = :claimId
    ];
  }

  @IsTest
  static void assignedClaim_getsOneUnassignedWorkOrder() {
    Test.startTest();
    Claim__c claim = insertClaims(1)[0];
    Test.stopTest();

    Assert.areEqual(
      'Assigned',
      [SELECT Status__c FROM Claim__c WHERE Id = :claim.Id].Status__c,
      'Precondition: routed to a center'
    );
    List<Work_Order__c> orders = workOrders(claim.Id);
    Assert.areEqual(1, orders.size(), 'One work order per assigned claim');
    Assert.areEqual(
      'Unassigned',
      orders[0].Status__c,
      'Waits for a dispatcher'
    );
  }

  @IsTest
  static void unroutedClaim_getsNoWorkOrder() {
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
    c.Postal_Code__c = '999999'; // no center serves it
    insert c;

    Assert.areEqual(0, workOrders(c.Id).size(), 'No center, no work order');
  }

  @IsTest
  static void reassignedAgain_doesNotDuplicateOpenWorkOrder() {
    Claim__c claim = insertClaims(1)[0];
    Test.startTest();
    update new Claim__c(Id = claim.Id, Status__c = 'In Repair');
    update new Claim__c(Id = claim.Id, Status__c = 'Assigned');
    Test.stopTest();

    Assert.areEqual(
      1,
      workOrders(claim.Id).size(),
      'Existing open work order is reused'
    );
  }

  @IsTest
  static void claimMovedToAnotherCenter_resetsOpenWorkOrder() {
    Claim__c claim = insertClaims(1)[0];
    Work_Order__c wo = [
      SELECT Id
      FROM Work_Order__c
      WHERE Claim__c = :claim.Id
    ];
    wo.Technician__c = [SELECT Id FROM Contact LIMIT 1].Id;
    wo.Scheduled_Start__c = Datetime.now();
    wo.Status__c = 'Scheduled';
    update wo;

    Test.startTest();
    update new Claim__c(
      Id = claim.Id,
      Service_Center__c = [SELECT Id FROM Account WHERE Name = 'South Chennai']
      .Id
    );
    Test.stopTest();

    Work_Order__c after = workOrders(claim.Id)[0];
    Assert.areEqual(
      'Unassigned',
      after.Status__c,
      'Back in the new center\'s queue'
    );
    Assert.isNull(after.Technician__c, 'Old center\'s technician removed');
    Assert.isNull(after.Scheduled_Start__c, 'Old schedule cleared');
  }

  @IsTest
  static void bulkInsert_createsWorkOrdersForAll() {
    Test.startTest();
    insertClaims(200);
    Test.stopTest();

    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Work_Order__c WHERE Status__c = 'Unassigned'],
      'One work order per claim'
    );
  }
}
