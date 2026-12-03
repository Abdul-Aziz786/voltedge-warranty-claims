/**
 * ClaimNotificationService: customer emails on assignment, rejection and quote; custom notification to the partner
 * users of the assigned center. North (600001) has a partner user, Quiet (600017) has none.
 */
@IsTest
private class ClaimNotificationServiceTest {
  @TestSetup
  static void setup() {
    System.runAs(TestDataFactory.portalAccountOwner()) {
      Account north = TestDataFactory.serviceCenter('South');
      north.Name = 'North Partner';
      north.Max_Open_Work_Orders__c = 500;
      Account quiet = TestDataFactory.serviceCenter('South');
      quiet.Name = 'Quiet Center';
      insert new List<Account>{ north, quiet };
      insert new List<Service_Area__c>{
        new Service_Area__c(
          Service_Center__c = north.Id,
          Postal_Code__c = '600001'
        ),
        new Service_Area__c(
          Service_Center__c = quiet.Id,
          Postal_Code__c = '600017'
        )
      };
      TestDataFactory.partnerUser(
        north.Id,
        new List<String>{ 'VoltEdge_Technician' }
      );
      insert TestDataFactory.customer();
      insert TestDataFactory.product('AC');
    }
  }

  private static Account customer() {
    return [
      SELECT Id, PersonContactId
      FROM Account
      WHERE IsPersonAccount = TRUE
      LIMIT 1
    ];
  }

  private static List<Claim__c> insertClaims(
    Integer n,
    String postalCode,
    Date purchased
  ) {
    Id customerId = customer().Id;
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    List<Asset> assets = new List<Asset>();
    for (Integer i = 0; i < n; i++) {
      assets.add(TestDataFactory.asset(customerId, productId, purchased));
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

  private static Id templateId(String developerName) {
    return [SELECT Id FROM EmailTemplate WHERE DeveloperName = :developerName]
    .Id;
  }

  private static User northPartner() {
    return [
      SELECT Id
      FROM User
      WHERE Contact.Account.Name = 'North Partner' AND IsActive = TRUE
      LIMIT 1
    ];
  }

  @IsTest
  static void assigned_emailsCustomerAndNotifiesCenterPartners() {
    Claim__c claim = insertClaims(1, '600001', Date.today())[0];

    Assert.areEqual(1, ClaimNotificationService.sentEmails.size(), 'One email');
    Messaging.SingleEmailMessage m = ClaimNotificationService.sentEmails[0];
    Assert.areEqual(
      templateId('Claim_Assigned'),
      m.getTemplateId(),
      'Assigned template'
    );
    Assert.areEqual(
      customer().PersonContactId,
      m.getTargetObjectId(),
      'To the customer'
    );
    Assert.areEqual(claim.Id, m.getWhatId(), 'Merges the claim');
    Assert.areEqual(
      new Set<String>{ northPartner().Id },
      ClaimNotificationService.notifiedByClaim.get(claim.Id),
      'North partner users get the bell notification'
    );
  }

  @IsTest
  static void centerWithoutPartnerUsers_emailOnlyNoNotification() {
    Claim__c claim = insertClaims(1, '600017', Date.today())[0];
    Assert.areEqual(
      1,
      ClaimNotificationService.sentEmails.size(),
      'Customer still told'
    );
    Assert.isFalse(
      ClaimNotificationService.notifiedByClaim.containsKey(claim.Id),
      'Nobody on the portal to notify'
    );
  }

  @IsTest
  static void reassigned_emailsAgainAndNotifiesNewCenter() {
    Claim__c claim = insertClaims(1, '600017', Date.today())[0];
    ClaimNotificationService.sentEmails.clear();
    update new Claim__c(
      Id = claim.Id,
      Service_Center__c = [SELECT Id FROM Account WHERE Name = 'North Partner']
      .Id
    );
    Assert.areEqual(
      1,
      ClaimNotificationService.sentEmails.size(),
      'Customer told about the new center'
    );
    Assert.isTrue(
      ClaimNotificationService.notifiedByClaim.containsKey(claim.Id),
      'New center notified'
    );
  }

  @IsTest
  static void rejected_emailsRejection() {
    Claim__c claim = insertClaims(1, '600001', Date.today().addYears(-10))[0];
    Assert.areEqual(
      'Rejected',
      [SELECT Status__c FROM Claim__c WHERE Id = :claim.Id].Status__c,
      'Setup: expired'
    );
    Assert.areEqual(1, ClaimNotificationService.sentEmails.size(), 'One email');
    Assert.areEqual(
      templateId('Claim_Rejected'),
      ClaimNotificationService.sentEmails[0].getTemplateId(),
      'Rejected template'
    );
    Assert.isTrue(
      ClaimNotificationService.notifiedByClaim.isEmpty(),
      'No center involved'
    );
  }

  @IsTest
  static void quoteOffered_emailsQuote() {
    Claim__c claim = insertClaims(1, '600001', Date.today().addYears(-10))[0];
    ClaimNotificationService.sentEmails.clear();
    update new Claim__c(
      Id = claim.Id,
      Quote_Amount__c = 2500,
      Quote_Status__c = 'Offered'
    );
    Assert.areEqual(1, ClaimNotificationService.sentEmails.size(), 'One email');
    Assert.areEqual(
      templateId('Paid_Repair_Quote'),
      ClaimNotificationService.sentEmails[0].getTemplateId(),
      'Quote template'
    );
  }

  @IsTest
  static void unrelatedEdit_sendsNothing() {
    Claim__c claim = insertClaims(1, '600001', Date.today())[0];
    ClaimNotificationService.sentEmails.clear();
    ClaimNotificationService.notifiedByClaim.clear();
    update new Claim__c(
      Id = claim.Id,
      Description__c = 'Customer called again'
    );
    Assert.isTrue(
      ClaimNotificationService.sentEmails.isEmpty(),
      'No email for a description edit'
    );
    Assert.isTrue(
      ClaimNotificationService.notifiedByClaim.isEmpty(),
      'No notification either'
    );
  }

  @IsTest
  static void customerWithoutEmail_skipped() {
    Account c = customer();
    update new Account(Id = c.Id, PersonEmail = null);
    insertClaims(1, '600001', Date.today());
    Assert.isTrue(
      ClaimNotificationService.sentEmails.isEmpty(),
      'Nobody to email'
    );
  }

  @IsTest
  static void bulk200_oneSendEmailCall() {
    Test.startTest();
    insertClaims(200, '600001', Date.today());
    Integer sendCalls = Limits.getEmailInvocations();
    Test.stopTest();
    Assert.areEqual(
      200,
      ClaimNotificationService.sentEmails.size(),
      'Every customer email'
    );
    Assert.isTrue(
      sendCalls <= 1,
      'At most one sendEmail call (limit is 10 per transaction): ' + sendCalls
    );
    Test.getEventBus().deliver();
    Assert.isTrue(
      [SELECT COUNT() FROM Error_Log__c] <= 2,
      'Failures, if any, are logged once per kind'
    );
    Assert.areEqual(
      200,
      ClaimNotificationService.notifiedByClaim.size(),
      'A notification per claim'
    );
  }
}
