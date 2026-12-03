/**
 * Paid repair quotes: Asha and Ravi each have an out-of-warranty claim (rejected by eligibility) that an agent quoted.
 */
@IsTest
@SuppressWarnings(
  'PMD.AvoidNonRestrictiveQueries'
) // reads the test's own data; test isolation keeps it small
private class PaidRepairQuoteServiceTest {
  @TestSetup
  static void setup() {
    System.runAs(TestDataFactory.portalAccountOwner()) {
      Account center = TestDataFactory.serviceCenter('South');
      insert center;
      insert new Service_Area__c(
        Service_Center__c = center.Id,
        Postal_Code__c = '600001'
      );
      Account asha = TestDataFactory.customer();
      asha.LastName = 'Asha';
      Account ravi = TestDataFactory.customer();
      ravi.LastName = 'Ravi';
      insert new List<Account>{ asha, ravi };
      Product2 ac = TestDataFactory.product('AC');
      insert ac;
      Date longAgo = Date.today().addYears(-10);
      List<Asset> assets = new List<Asset>{
        TestDataFactory.asset(asha.Id, ac.Id, longAgo),
        TestDataFactory.asset(ravi.Id, ac.Id, longAgo)
      };
      insert assets;
      insert new List<Claim__c>{
        TestDataFactory.claim(asha.Id, assets[0].Id),
        TestDataFactory.claim(ravi.Id, assets[1].Id)
      };
      List<Claim__c> claims = [SELECT Id FROM Claim__c];
      for (Claim__c c : claims) {
        c.Quote_Amount__c = 1500;
        c.Quote_Status__c = 'Offered';
      }
      update claims;
      List<String> perms = new List<String>{ 'VoltEdge_Customer_Portal' };
      TestDataFactory.customerUser(asha.Id, perms);
      TestDataFactory.customerUser(ravi.Id, perms);
    }
  }

  private static User customerUser(String lastName) {
    return [
      SELECT Id
      FROM User
      WHERE Contact.LastName = :lastName AND IsActive = TRUE
    ];
  }

  private static Claim__c claimOf(String lastName) {
    return [
      SELECT
        Id,
        Status__c,
        Claim_Type__c,
        Quote_Status__c,
        Service_Center__c,
        (SELECT Id FROM Work_Orders__r)
      FROM Claim__c
      WHERE Customer__r.LastName = :lastName
    ];
  }

  private static void respond(Id claimId, Boolean accepted) {
    PaidRepairQuoteService.Response r = new PaidRepairQuoteService.Response();
    r.claimId = claimId;
    r.accepted = accepted;
    PaidRepairQuoteService.respond(
      new List<PaidRepairQuoteService.Response>{ r }
    );
  }

  private static String errorOf(Id claimId, Boolean accepted) {
    try {
      respond(claimId, accepted);
    } catch (PaidRepairQuoteService.QuoteException e) {
      return e.getMessage();
    }
    return null;
  }

  @IsTest
  static void setup_claimsAreRejectedWithOpenQuote() {
    Claim__c c = claimOf('Asha');
    Assert.areEqual('Rejected', c.Status__c, 'Expired warranty');
    Assert.areEqual('Offered', c.Quote_Status__c, 'Quote open');
  }

  @IsTest
  static void respond_accept_claimApprovedRoutedWithWorkOrder() {
    Id claimId = claimOf('Asha').Id;
    Test.startTest();
    System.runAs(customerUser('Asha')) {
      respond(claimId, true);
    }
    Test.stopTest();
    Claim__c c = claimOf('Asha');
    Assert.areEqual('Accepted', c.Quote_Status__c, 'Quote accepted');
    Assert.areEqual('Paid Repair', c.Claim_Type__c, 'Now a paid repair');
    Assert.isNotNull(c.Service_Center__c, 'Routed like any approved claim');
    Assert.areEqual(1, c.Work_Orders__r.size(), 'Work order opened');
  }

  @IsTest
  static void respond_decline_claimStaysRejected() {
    Id claimId = claimOf('Asha').Id;
    System.runAs(customerUser('Asha')) {
      respond(claimId, false);
    }
    Claim__c c = claimOf('Asha');
    Assert.areEqual('Declined', c.Quote_Status__c, 'Quote declined');
    Assert.areEqual('Rejected', c.Status__c, 'Nothing else changes');
    Assert.isNull(c.Service_Center__c, 'Not routed');
  }

  @IsTest
  static void respond_otherCustomersClaim_refusedAndUnchanged() {
    Id raviClaim = claimOf('Ravi').Id;
    String error;
    System.runAs(customerUser('Asha')) {
      error = errorOf(raviClaim, true);
    }
    Assert.areEqual(Label.CP_Quote_Unavailable, error, 'Not her claim');
    Assert.areEqual(
      'Offered',
      claimOf('Ravi').Quote_Status__c,
      'Ravi still decides'
    );
  }

  @IsTest
  static void respond_alreadyAnswered_refused() {
    Id claimId = claimOf('Asha').Id;
    String error;
    System.runAs(customerUser('Asha')) {
      respond(claimId, false);
      error = errorOf(claimId, true);
    }
    Assert.areEqual(Label.CP_Quote_Unavailable, error, 'Answer is final');
    Assert.areEqual(
      'Declined',
      claimOf('Asha').Quote_Status__c,
      'First answer kept'
    );
  }

  @IsTest
  static void respond_internalUser_refused() {
    Assert.areEqual(
      Label.CP_Quote_Unavailable,
      errorOf(claimOf('Asha').Id, true),
      'Only the customer answers their quote'
    );
  }

  @IsTest
  static void quoteOnClaimNotRejected_blocked() {
    Claim__c c = claimOf('Asha');
    c.Status__c = 'Needs Review';
    try {
      update c;
      Assert.fail('Quote_Needs_Rejected_Claim should block this');
    } catch (DmlException e) {
      Assert.isTrue(e.getMessage().contains('rejected claim'), e.getMessage());
    }
  }

  @IsTest
  static void respond_bulk200Accepted_allRouted() {
    Account asha = [SELECT Id FROM Account WHERE LastName = 'Asha'];
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < 200; i++) {
      assets.add(
        TestDataFactory.asset(asha.Id, productId, Date.today().addYears(-10))
      );
    }
    insert assets;
    List<Claim__c> claims = new List<Claim__c>();
    for (Asset a : assets) {
      Claim__c c = TestDataFactory.claim(asha.Id, a.Id);
      claims.add(c);
    }
    insert claims;
    List<PaidRepairQuoteService.Response> responses = new List<PaidRepairQuoteService.Response>();
    for (Claim__c c : claims) {
      c.Status__c = 'Rejected'; // eligibility may flag some as duplicates instead
      c.Quote_Amount__c = 900;
      c.Quote_Status__c = 'Offered';
      PaidRepairQuoteService.Response r = new PaidRepairQuoteService.Response();
      r.claimId = c.Id;
      r.accepted = true;
      responses.add(r);
    }
    update claims;
    Test.startTest();
    System.runAs(customerUser('Asha')) {
      PaidRepairQuoteService.respond(responses);
    }
    Test.stopTest();
    Assert.areEqual(
      200,
      [
        SELECT COUNT()
        FROM Claim__c
        WHERE
          Id IN :claims
          AND Claim_Type__c = 'Paid Repair'
          AND Status__c != 'Rejected'
      ],
      'All 200 accepted in one call'
    );
  }
}
