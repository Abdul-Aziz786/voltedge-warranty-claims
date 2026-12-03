@IsTest
@SuppressWarnings(
  'PMD.ApexUnitTestClassShouldHaveAsserts'
) // several tests assert through assertDecision()
private class ClaimEligibilityServiceTest {
  // Dates are derived from the deployed rule so tests don't break when the business changes terms.
  private static final Warranty_Rule__mdt AC_RULE = WarrantyRules.byFamily()
    .get('AC');

  @TestSetup
  static void setup() {
    Account customer = TestDataFactory.customer();
    Account otherCustomer = TestDataFactory.customer();
    insert new List<Account>{ customer, otherCustomer };
    Product2 ac = TestDataFactory.product('AC');
    insert ac;

    Integer months = AC_RULE.Warranty_Months__c.intValue();
    Asset inWarranty = TestDataFactory.asset(
      customer.Id,
      ac.Id,
      Date.today().addMonths(-1)
    );
    inWarranty.Name = 'InWarranty';
    Asset expired = TestDataFactory.asset(
      customer.Id,
      ac.Id,
      Date.today().addMonths(-(months + 1))
    );
    expired.Name = 'Expired';
    Asset noDate = TestDataFactory.asset(customer.Id, ac.Id, null);
    noDate.Name = 'NoDate';
    Asset othersAsset = TestDataFactory.asset(
      otherCustomer.Id,
      ac.Id,
      Date.today().addMonths(-1)
    );
    othersAsset.Name = 'OthersAsset';
    insert new List<Asset>{ inWarranty, expired, noDate, othersAsset };
  }

  private static Asset assetNamed(String name) {
    return [SELECT Id, AccountId FROM Asset WHERE Name = :name];
  }

  private static Claim__c insertClaim(Asset a, String fault) {
    Claim__c c = TestDataFactory.claim(a.AccountId, a.Id);
    c.Fault_Category__c = fault;
    insert c;
    return [
      SELECT
        Status__c,
        Eligibility_Result__c,
        Rejection_Reason__c,
        Claim_Type__c
      FROM Claim__c
      WHERE Id = :c.Id
    ];
  }

  private static void assertDecision(
    Claim__c c,
    String result,
    String reason,
    String status
  ) {
    Assert.areEqual(result, c.Eligibility_Result__c, 'Eligibility result');
    Assert.areEqual(reason, c.Rejection_Reason__c, 'Rejection reason');
    Assert.areEqual(status, c.Status__c, 'Status');
  }

  @IsTest
  static void evaluate_inWarrantyValidFault_autoApproved() {
    Claim__c c = insertClaim(assetNamed('InWarranty'), 'Not Cooling');
    assertDecision(c, 'Auto-Approved', null, 'Approved');
    Assert.areEqual('In Warranty', c.Claim_Type__c, 'Claim type');
  }

  @IsTest
  static void evaluate_expiredWarranty_rejectedAsPaidRepair() {
    Claim__c c = insertClaim(assetNamed('Expired'), 'Not Cooling');
    assertDecision(c, 'Rejected', 'Out of Warranty', 'Rejected');
    Assert.areEqual(
      'Paid Repair',
      c.Claim_Type__c,
      'Out-of-warranty claims become paid repairs'
    );
  }

  @IsTest
  static void evaluate_assetOfAnotherCustomer_rejectedInvalidSerial() {
    Asset others = assetNamed('OthersAsset');
    Claim__c c = TestDataFactory.claim(
      assetNamed('InWarranty').AccountId,
      others.Id
    );
    insert c;
    c = [
      SELECT Status__c, Eligibility_Result__c, Rejection_Reason__c
      FROM Claim__c
      WHERE Id = :c.Id
    ];
    assertDecision(c, 'Rejected', 'Invalid Serial', 'Rejected');
  }

  @IsTest
  static void evaluate_excludedFault_rejected() {
    String excluded = new List<String>(
      WarrantyRules.excludedFaults(AC_RULE)
    )[0];
    Claim__c c = insertClaim(assetNamed('InWarranty'), excluded);
    assertDecision(c, 'Rejected', 'Excluded Fault', 'Rejected');
  }

  @IsTest
  static void evaluate_faultOther_needsReview() {
    Claim__c c = insertClaim(assetNamed('InWarranty'), 'Other');
    assertDecision(c, 'Needs Review', null, 'Needs Review');
  }

  @IsTest
  static void evaluate_noPurchaseDate_needsReview() {
    Claim__c c = insertClaim(assetNamed('NoDate'), 'Not Cooling');
    assertDecision(c, 'Needs Review', null, 'Needs Review');
  }

  @IsTest
  static void evaluate_openClaimInWindow_rejectedDuplicate() {
    Asset a = assetNamed('InWarranty');
    insertClaim(a, 'Not Cooling');
    Claim__c second = insertClaim(a, 'Leakage');
    assertDecision(second, 'Rejected', 'Duplicate', 'Rejected');
  }

  @IsTest
  static void evaluate_earlierClaimWasRejected_notDuplicate() {
    Asset a = assetNamed('InWarranty');
    Claim__c first = insertClaim(a, 'Physical Damage'); // excluded -> rejected
    Assert.areEqual(
      'Rejected',
      first.Status__c,
      'Precondition: first claim rejected'
    );

    Claim__c second = insertClaim(a, 'Not Cooling');
    assertDecision(second, 'Auto-Approved', null, 'Approved');
  }

  @IsTest
  static void evaluate_twoClaimsSameAssetSameInsert_secondIsDuplicate() {
    Asset a = assetNamed('InWarranty');
    List<Claim__c> claims = new List<Claim__c>{
      TestDataFactory.claim(a.AccountId, a.Id),
      TestDataFactory.claim(a.AccountId, a.Id)
    };
    insert claims;

    Map<Id, Claim__c> saved = new Map<Id, Claim__c>(
      [SELECT Rejection_Reason__c, Status__c FROM Claim__c]
    );
    Assert.areEqual(
      'Approved',
      saved.get(claims[0].Id).Status__c,
      'First claim approved'
    );
    Assert.areEqual(
      'Duplicate',
      saved.get(claims[1].Id).Rejection_Reason__c,
      'Second claim in same insert is a duplicate'
    );
  }

  @IsTest
  static void evaluate_bulk200Claims_allDecidedWithinLimits() {
    Account customer = [
      SELECT Id
      FROM Account
      WHERE Id = :assetNamed('InWarranty').AccountId
    ];
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < 200; i++) {
      assets.add(
        TestDataFactory.asset(
          customer.Id,
          productId,
          Date.today().addMonths(-1)
        )
      );
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Asset a : assets) {
      claims.add(TestDataFactory.claim(customer.Id, a.Id));
    }

    Test.startTest();
    insert claims;
    Integer queries = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Claim__c WHERE Status__c = 'Approved'],
      'All 200 claims approved'
    );
    Assert.isTrue(
      queries <= 7,
      'Eligibility (2) + assignment (2) + work orders (1) + sharing (2) must use a fixed number of queries, used: ' +
      queries
    );
  }

  @IsTest
  static void evaluate_agentCannotSeeExistingClaim_stillDetectsDuplicate() {
    Asset a = assetNamed('InWarranty');
    insertClaim(a, 'Not Cooling'); // owned by the admin; Claim OWD is Private
    User agent = TestDataFactory.userWithPermissionSets(
      new List<String>{ 'VoltEdge_Support_Agent' }
    );
    // Agent needs read access to the customer and asset to raise the claim.
    insert new AccountShare(
      AccountId = a.AccountId,
      UserOrGroupId = agent.Id,
      AccountAccessLevel = 'Read',
      OpportunityAccessLevel = 'None',
      CaseAccessLevel = 'None'
    );

    Claim__c second;
    System.runAs(agent) {
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM Claim__c],
        'Precondition: agent cannot see the first claim'
      );
      second = TestDataFactory.claim(a.AccountId, a.Id);
      insert second;
    }
    second = [SELECT Rejection_Reason__c FROM Claim__c WHERE Id = :second.Id];
    Assert.areEqual(
      'Duplicate',
      second.Rejection_Reason__c,
      'Duplicate check must ignore the user\'s sharing'
    );
  }
}
