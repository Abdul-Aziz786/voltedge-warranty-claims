/**
 * Contract for ClaimSharingService (owner-written). Two partner centers, each with one partner user:
 * North serves 600001, South serves 600017. Claims route by postal code through the normal claim trigger.
 */
@IsTest
@SuppressWarnings(
  'PMD.AvoidNonRestrictiveQueries'
) // reads the test's own data; test isolation keeps it small
private class ClaimSharingServiceTest {
  private static final List<String> PARTNER_PERMS = new List<String>{
    'VoltEdge_Technician'
  };

  @TestSetup
  static void setup() {
    System.runAs(TestDataFactory.portalAccountOwner()) {
      Account north = TestDataFactory.serviceCenter('South');
      north.Name = 'North Partner';
      north.Max_Open_Work_Orders__c = 500;
      Account south = TestDataFactory.serviceCenter('South');
      south.Name = 'South Partner';
      Account noPortal = TestDataFactory.serviceCenter('South');
      noPortal.Name = 'No Portal Center';
      insert new List<Account>{ north, south, noPortal };
      insert new List<Service_Area__c>{
        new Service_Area__c(
          Service_Center__c = north.Id,
          Postal_Code__c = '600001'
        ),
        new Service_Area__c(
          Service_Center__c = south.Id,
          Postal_Code__c = '600017'
        ),
        new Service_Area__c(
          Service_Center__c = noPortal.Id,
          Postal_Code__c = '600040'
        )
      };
      TestDataFactory.partnerUser(north.Id, PARTNER_PERMS);
      TestDataFactory.partnerUser(south.Id, PARTNER_PERMS);
      insert TestDataFactory.customer();
      insert TestDataFactory.product('AC');
    }
  }

  private static List<Claim__c> insertClaims(Integer n, String postalCode) {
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
      c.Postal_Code__c = postalCode;
      claims.add(c);
    }
    insert claims;
    return claims;
  }

  private static Id center(String name) {
    return [SELECT Id FROM Account WHERE Name = :name].Id;
  }

  private static User partnerOf(String centerName) {
    return [
      SELECT Id
      FROM User
      WHERE Contact.Account.Name = :centerName AND IsActive = TRUE
      LIMIT 1
    ];
  }

  private static Integer visibleClaims(String centerName) {
    Integer n;
    System.runAs(partnerOf(centerName)) {
      n = [SELECT COUNT() FROM Claim__c];
    }
    return n;
  }

  private static Integer centerShares() {
    return [
      SELECT COUNT()
      FROM Claim__Share
      WHERE RowCause = :Schema.Claim__Share.RowCause.Service_Center__c
    ];
  }

  @IsTest
  static void assignedClaim_visibleToItsCenterOnly() {
    Test.startTest();
    insertClaims(1, '600001');
    Test.stopTest();

    Assert.areEqual(
      1,
      visibleClaims('North Partner'),
      'Assigned center sees the claim'
    );
    Assert.areEqual(
      0,
      visibleClaims('South Partner'),
      'Other centers must not'
    );
  }

  @IsTest
  static void claimMovedToAnotherCenter_accessMovesWithIt() {
    Claim__c claim = insertClaims(1, '600001')[0];
    Test.startTest();
    update new Claim__c(
      Id = claim.Id,
      Service_Center__c = center('South Partner')
    );
    Test.stopTest();

    Assert.areEqual(
      0,
      visibleClaims('North Partner'),
      'Old center loses access'
    );
    Assert.areEqual(
      1,
      visibleClaims('South Partner'),
      'New center gains access'
    );
    Assert.areEqual(1, centerShares(), 'Old share removed, not left behind');
  }

  @IsTest
  static void claimLosesCenter_accessRemoved() {
    Claim__c claim = insertClaims(1, '600001')[0];
    Test.startTest();
    update new Claim__c(
      Id = claim.Id,
      Service_Center__c = null,
      Status__c = 'Needs Review'
    );
    Test.stopTest();

    Assert.areEqual(
      0,
      visibleClaims('North Partner'),
      'No center, no partner access'
    );
    Assert.areEqual(0, centerShares(), 'Share removed');
  }

  @IsTest
  static void ownerChange_keepsPartnerAccess() {
    Claim__c claim = insertClaims(1, '600001')[0];
    User newOwner = TestDataFactory.userWithPermissionSets(
      new List<String>{ 'VoltEdge_Support_Agent' }
    );
    Test.startTest();
    update new Claim__c(Id = claim.Id, OwnerId = newOwner.Id);
    Test.stopTest();

    Assert.areEqual(
      1,
      visibleClaims('North Partner'),
      'Apex managed shares survive an owner change (Manual ones do not)'
    );
  }

  @IsTest
  static void partnerCanUpdateWorkOrderOfSharedClaim() {
    Claim__c claim = insertClaims(1, '600001')[0];
    Work_Order__c wo = [
      SELECT Id
      FROM Work_Order__c
      WHERE Claim__c = :claim.Id
    ];
    Test.startTest();
    System.runAs(partnerOf('North Partner')) {
      update new Work_Order__c(Id = wo.Id, Status__c = 'In Progress');
    }
    Test.stopTest();

    Assert.areEqual(
      'In Progress',
      [SELECT Status__c FROM Work_Order__c WHERE Id = :wo.Id].Status__c,
      'Edit on the claim lets the partner work its work order'
    );
  }

  @IsTest
  static void centerWithoutPartnerUsers_noErrorNoShare() {
    Test.startTest();
    insertClaims(1, '600040');
    Test.stopTest();

    Assert.areEqual(0, centerShares(), 'Nobody to share with yet');
  }

  @IsTest
  static void bulk200_oneSharePerClaim() {
    Test.startTest();
    insertClaims(200, '600001');
    Test.stopTest();

    Assert.areEqual(200, centerShares(), 'One share per claim');
    Assert.areEqual(
      200,
      visibleClaims('North Partner'),
      'Partner sees all of them'
    );
  }

  @IsTest
  static void partnerSeesApplianceButNotCustomerAsset() {
    Claim__c claim = insertClaims(1, '600001')[0];
    Id assetId = [SELECT Asset__c FROM Claim__c WHERE Id = :claim.Id].Asset__c;
    List<Claim__c> visible;
    Integer assetsVisible;
    Test.startTest();
    System.runAs(partnerOf('North Partner')) {
      visible = CustomerPortalController.getMyClaims();
      assetsVisible = [SELECT COUNT() FROM Asset WHERE Id = :assetId];
    }
    Test.stopTest();

    Assert.isNotNull(
      visible[0].Product_Name__c,
      'Partner knows which product to repair'
    );
    Assert.isNotNull(visible[0].Asset_Serial__c, 'and its serial number');
    Assert.areEqual(
      0,
      assetsVisible,
      'without access to the customer\'s asset or account'
    );
  }

  @IsTest
  static void customerRaisesClaim_centerGetsAccess() {
    // Raised in the portal: the intake queue owns it, and the share is written after commit by the event trigger.
    Id customerId = [
      SELECT Id
      FROM Account
      WHERE IsPersonAccount = TRUE
      LIMIT 1
    ]
    .Id;
    User customer = TestDataFactory.customerUser(
      customerId,
      new List<String>{ 'VoltEdge_Customer_Portal' }
    );
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    Asset unit = TestDataFactory.asset(customerId, productId, Date.today());
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert unit; // own runAs block: avoids mixed DML after the user insert
    }
    Test.startTest();
    System.runAs(customer) {
      // Only the fields the portal form sets (raiseClaim).
      insert new Claim__c(
        Customer__c = customerId,
        Asset__c = unit.Id,
        Fault_Category__c = 'Not Cooling',
        Postal_Code__c = '600001'
      );
    }
    Test.stopTest();
    Test.getEventBus().deliver(); // Claim_Share_Request__e -> ClaimShareRequestTrigger
    Claim__c claim = [SELECT Service_Center__c, OwnerId FROM Claim__c];
    Assert.areEqual(center('North Partner'), claim.Service_Center__c, 'Routed');
    Assert.areEqual(
      [
        SELECT Id
        FROM Group
        WHERE Type = 'Queue' AND DeveloperName = 'Claim_Intake'
      ]
      .Id,
      claim.OwnerId,
      'Owned by the intake queue'
    );
    Assert.areEqual(
      1,
      visibleClaims('North Partner'),
      'A claim the customer raised reaches the center too'
    );
    System.runAs(customer) {
      Assert.areEqual(
        1,
        CustomerPortalController.getMyClaims().size(),
        'Customer still sees it (sharing set)'
      );
    }
  }

  // ---- Recalculation (ClaimShareRecalcBatch -> ClaimSharingService.recalculate)

  private static void runRecalc() {
    Test.startTest();
    Database.executeBatch(new ClaimShareRecalcBatch(), 2000); // tests run a single execute()
    Test.stopTest();
  }

  private static Id shareGroupOf(Id claimId) {
    return [
      SELECT UserOrGroupId
      FROM Claim__Share
      WHERE
        ParentId = :claimId
        AND RowCause = :Schema.Claim__Share.RowCause.Service_Center__c
    ]
    .UserOrGroupId;
  }

  @IsTest
  static void recalc_centerJoinsPortalLater_oldClaimsShared() {
    insertClaims(2, '600040');
    Assert.areEqual(0, centerShares(), 'Setup: nobody to share with yet');
    System.runAs(new User(Id = UserInfo.getUserId())) {
      TestDataFactory.partnerUser(center('No Portal Center'), PARTNER_PERMS);
    }
    runRecalc();
    Assert.areEqual(
      2,
      centerShares(),
      'Both claims shared once the center has partner users'
    );
    Assert.areEqual(
      2,
      visibleClaims('No Portal Center'),
      'The new partner user sees them'
    );
  }

  @IsTest
  static void recalc_wrongAndStaleShares_removed() {
    Claim__c north = insertClaims(1, '600001')[0];
    Claim__c south = insertClaims(1, '600017')[0];
    Claim__c noCenter = insertClaims(1, '600001')[0];
    update new Claim__c(
      Id = noCenter.Id,
      Service_Center__c = null,
      Status__c = 'Needs Review'
    );
    Id northGroup = shareGroupOf(north.Id);
    Id southGroup = shareGroupOf(south.Id);
    // Damage: North's claim also shared to South, and the center-less claim still shared to North.
    insert new List<Claim__Share>{
      new Claim__Share(
        ParentId = north.Id,
        UserOrGroupId = southGroup,
        AccessLevel = 'Edit',
        RowCause = Schema.Claim__Share.RowCause.Service_Center__c
      ),
      new Claim__Share(
        ParentId = noCenter.Id,
        UserOrGroupId = northGroup,
        AccessLevel = 'Edit',
        RowCause = Schema.Claim__Share.RowCause.Service_Center__c
      )
    };
    runRecalc();
    Assert.areEqual(
      northGroup,
      shareGroupOf(north.Id),
      'Only its own center remains'
    );
    Assert.areEqual(southGroup, shareGroupOf(south.Id), 'Untouched');
    Assert.areEqual(
      2,
      centerShares(),
      'Center-less claim lost its stale share'
    );
    Assert.areEqual(
      1,
      visibleClaims('South Partner'),
      'South sees only its own claim'
    );
  }

  @IsTest
  static void recalc_healthyShares_notRewritten() {
    insertClaims(3, '600001');
    Set<Id> before = new Map<Id, Claim__Share>(
        [
          SELECT Id
          FROM Claim__Share
          WHERE RowCause = :Schema.Claim__Share.RowCause.Service_Center__c
        ]
      )
      .keySet();
    runRecalc();
    Set<Id> after = new Map<Id, Claim__Share>(
        [
          SELECT Id
          FROM Claim__Share
          WHERE RowCause = :Schema.Claim__Share.RowCause.Service_Center__c
        ]
      )
      .keySet();
    Assert.areEqual(3, after.size(), 'One share per claim');
    Assert.areEqual(before, after, 'Same rows: nothing deleted and re-created');
  }

  @IsTest
  static void recalc_manualShareKept() {
    Claim__c claim = insertClaims(1, '600001')[0];
    User agent = TestDataFactory.userWithPermissionSets(
      new List<String>{ 'VoltEdge_Support_Agent' }
    );
    insert new Claim__Share(
      ParentId = claim.Id,
      UserOrGroupId = agent.Id,
      AccessLevel = 'Read',
      RowCause = Schema.Claim__Share.RowCause.Manual
    );
    runRecalc();
    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM Claim__Share
        WHERE
          ParentId = :claim.Id
          AND RowCause = :Schema.Claim__Share.RowCause.Manual
      ],
      'Only its own row cause is managed'
    );
  }

  @IsTest
  static void recalc_scheduleNightly_runsAt3am() {
    // Tests see the org's scheduled jobs; abort the real one (rolled back with the test).
    for (CronTrigger existing : [
      SELECT Id
      FROM CronTrigger
      WHERE CronJobDetail.Name = :ClaimShareRecalcBatch.JOB_NAME
    ]) {
      System.abortJob(existing.Id);
    }
    Id jobId = ClaimShareRecalcBatch.scheduleNightly();
    Assert.areEqual(
      '0 0 3 * * ?',
      [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId].CronExpression,
      'Daily at 3:00'
    );
  }
}
