@IsTest
private class CustomerPortalControllerTest {
  private static final List<String> CUSTOMER_PERMS = new List<String>{
    'VoltEdge_Customer_Portal'
  };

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
      List<Asset> assets = new List<Asset>{
        TestDataFactory.asset(asha.Id, ac.Id, Date.today()),
        TestDataFactory.asset(ravi.Id, ac.Id, Date.today())
      };
      insert assets;
      insert new List<Claim__c>{
        TestDataFactory.claim(asha.Id, assets[0].Id),
        TestDataFactory.claim(ravi.Id, assets[1].Id)
      };
      TestDataFactory.customerUser(asha.Id, CUSTOMER_PERMS);
      TestDataFactory.customerUser(ravi.Id, CUSTOMER_PERMS);
    }
  }

  private static User customerUser(String lastName) {
    return [
      SELECT Id
      FROM User
      WHERE Contact.LastName = :lastName AND IsActive = TRUE
    ];
  }

  @IsTest
  static void getMyClaims_returnsOnlyOwnClaims() {
    Id ashaAccount = [SELECT Id FROM Account WHERE LastName = 'Asha'].Id;
    List<Claim__c> claims;
    System.runAs(customerUser('Asha')) {
      claims = CustomerPortalController.getMyClaims();
    }
    Assert.areEqual(
      1,
      claims.size(),
      'Sharing set: only her own claim, though an agent created it'
    );
    Assert.areEqual(
      ashaAccount,
      [SELECT Customer__c FROM Claim__c WHERE Id = :claims[0].Id].Customer__c,
      'Her claim'
    );
    Assert.areEqual(
      'Assigned',
      claims[0].Status__c,
      'Status visible to the customer'
    );
  }

  @IsTest
  static void customer_canRegisterApplianceAndRaiseClaim() {
    Account asha = [SELECT Id FROM Account WHERE LastName = 'Asha'];
    Id productId = [SELECT Id FROM Product2 LIMIT 1].Id;
    Claim__c claim;
    System.runAs(customerUser('Asha')) {
      Asset appliance = new Asset(
        Name = 'Appliance SN-NEW-1',
        AccountId = asha.Id,
        Product2Id = productId,
        SerialNumber = 'SN-NEW-1',
        PurchaseDate = Date.today()
      );
      insert as user appliance;
      claim = new Claim__c(
        Customer__c = asha.Id,
        Asset__c = appliance.Id,
        Fault_Category__c = 'Leakage',
        Postal_Code__c = '600001'
      );
      insert as user claim;
      Assert.areEqual(
        2,
        CustomerPortalController.getMyClaims().size(),
        'New claim shows in her list'
      );
    }
    Assert.areEqual(
      'Assigned',
      [SELECT Status__c FROM Claim__c WHERE Id = :claim.Id].Status__c,
      'Portal claims go through eligibility and routing'
    );
  }

  @IsTest
  static void customer_cannotRaiseClaimOnSomeoneElsesAppliance() {
    Account asha = [SELECT Id FROM Account WHERE LastName = 'Asha'];
    Id raviAsset = [SELECT Id FROM Asset WHERE Account.LastName = 'Ravi'].Id;
    Boolean blocked = false;
    System.runAs(customerUser('Asha')) {
      try {
        insert as user new Claim__c(
          Customer__c = asha.Id,
          Asset__c = raviAsset,
          Fault_Category__c = 'Leakage',
          Postal_Code__c = '600001'
        );
      } catch (DmlException e) {
        blocked = true;
      }
    }
    List<Claim__c> saved = [
      SELECT Status__c
      FROM Claim__c
      WHERE Asset__c = :raviAsset AND Customer__c = :asha.Id
    ];
    // She can't see Ravi's appliance, so the lookup is refused; if it ever got through, eligibility must reject it.
    Assert.isTrue(
      blocked || saved[0].Status__c == 'Rejected',
      'Claim on another customer\'s appliance must not be accepted'
    );
  }
}
