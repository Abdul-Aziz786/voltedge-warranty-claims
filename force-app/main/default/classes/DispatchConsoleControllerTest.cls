@IsTest
@SuppressWarnings(
  'PMD.AvoidNonRestrictiveQueries'
) // reads the test's own data; test isolation keeps it small
private class DispatchConsoleControllerTest {
  @TestSetup
  static void setup() {
    Account center = TestDataFactory.serviceCenter('South');
    center.Name = 'Dispatch Center';
    Account other = TestDataFactory.serviceCenter('South');
    other.Name = 'Other Center';
    insert new List<Account>{ center, other };
    insert new Service_Area__c(
      Service_Center__c = center.Id,
      Postal_Code__c = '600001'
    );

    Contact acTech = TestDataFactory.technician(center.Id, 'AC');
    acTech.LastName = 'AC Tech';
    acTech.Max_Daily_Jobs__c = 1;
    Contact washerTech = TestDataFactory.technician(center.Id, 'Washer');
    washerTech.LastName = 'Washer Tech';
    Contact otherTech = TestDataFactory.technician(other.Id, 'AC');
    otherTech.LastName = 'Other Tech';
    insert new List<Contact>{ acTech, washerTech, otherTech };

    Part__c compressor = TestDataFactory.part(100);
    compressor.Compatible_Family__c = 'AC';
    Part__c drum = TestDataFactory.part(50);
    drum.Compatible_Family__c = 'Washer';
    insert new List<Part__c>{ compressor, drum };

    Account customer = TestDataFactory.customer();
    insert customer;
    Product2 ac = TestDataFactory.product('AC');
    insert ac;
    List<Asset> assets = new List<Asset>{
      TestDataFactory.asset(customer.Id, ac.Id, Date.today()),
      TestDataFactory.asset(customer.Id, ac.Id, Date.today())
    };
    insert assets;
    insert new List<Claim__c>{
      TestDataFactory.claim(customer.Id, assets[0].Id),
      TestDataFactory.claim(customer.Id, assets[1].Id)
    };
  }

  private static Id centerId() {
    return [SELECT Id FROM Account WHERE Name = 'Dispatch Center'].Id;
  }

  private static Id techId(String lastName) {
    return [SELECT Id FROM Contact WHERE LastName = :lastName].Id;
  }

  private static List<Work_Order__c> openOrders() {
    return [SELECT Id FROM Work_Order__c ORDER BY Name];
  }

  private static String assignError(Id workOrderId, Id technicianId) {
    try {
      DispatchConsoleController.assignTechnician(
        workOrderId,
        technicianId,
        null
      );
    } catch (AuraHandledException e) {
      return e.getMessage();
    }
    return null;
  }

  @IsTest
  static void readers_returnCenterQueueTechniciansAndParts() {
    List<Account> centers = DispatchConsoleController.getServiceCenters();
    List<Work_Order__c> queue = DispatchConsoleController.getUnassignedWorkOrders(
      centerId()
    );
    List<DispatchConsoleController.TechnicianLoad> techs = DispatchConsoleController.getTechnicians(
      centerId()
    );
    List<Part__c> parts = DispatchConsoleController.getCompatibleParts('AC');

    Assert.areEqual(2, centers.size(), 'Both active centers');
    Assert.areEqual(2, queue.size(), 'Both claims waiting');
    Assert.areEqual(
      'AC',
      queue[0].Claim__r.Asset__r.Product2.Family,
      'Product family for skill matching'
    );
    Assert.areEqual(2, techs.size(), 'Only this center\'s technicians');
    Assert.areEqual(0, techs[0].openJobs, 'Nobody busy yet');
    Assert.areEqual(1, parts.size(), 'Only AC-compatible parts');
    Assert.areEqual(
      0,
      DispatchConsoleController.getCompatibleParts(null).size(),
      'No family, no parts'
    );
  }

  @IsTest
  static void assign_skilledTechnicianWithCapacity_schedulesWorkOrder() {
    Id woId = openOrders()[0].Id;
    Test.startTest();
    DispatchConsoleController.assignTechnician(woId, techId('AC Tech'), null);
    Test.stopTest();

    Work_Order__c wo = [
      SELECT Status__c, Technician__c, Scheduled_Start__c
      FROM Work_Order__c
      WHERE Id = :woId
    ];
    Assert.areEqual('Scheduled', wo.Status__c, 'Dispatched');
    Assert.areEqual(techId('AC Tech'), wo.Technician__c, 'Technician set');
    Assert.isNotNull(wo.Scheduled_Start__c, 'Defaults to now');
    Assert.areEqual(
      1,
      DispatchConsoleController.getUnassignedWorkOrders(centerId()).size(),
      'Left the queue'
    );
  }

  @IsTest
  static void assign_rejectsInvalidChoices() {
    List<Work_Order__c> orders = openOrders();
    Assert.isTrue(
      assignError(orders[0].Id, techId('Washer Tech'))
        .contains('not skilled for AC'),
      'Skill check'
    );
    Assert.isTrue(
      assignError(orders[0].Id, techId('Other Tech'))
        .contains('does not work at'),
      'Center check'
    );
    Assert.isTrue(
      assignError(null, techId('AC Tech')).contains('Choose'),
      'Inputs required'
    );

    Assert.isNull(
      assignError(orders[0].Id, techId('AC Tech')),
      'First assignment works'
    );
    Assert.isTrue(
      assignError(orders[0].Id, techId('AC Tech'))
        .contains('already dispatched'),
      'No double dispatch'
    );
    Assert.isTrue(
      assignError(orders[1].Id, techId('AC Tech')).contains('fully booked'),
      'Capacity check (max 1)'
    );

    update new Contact(Id = techId('Washer Tech'), Active__c = false);
    Assert.isTrue(
      assignError(orders[1].Id, techId('Washer Tech')).contains('not active'),
      'Active check'
    );
  }

  @IsTest
  static void serviceManager_canDispatchOwnClaims() {
    User manager = TestDataFactory.userWithPermissionSets(
      new List<String>{ 'VoltEdge_Service_Manager' }
    );
    Id techId = techId('AC Tech');
    Id centerId = centerId();
    // In the org the Account criteria-based sharing rule grants Read on centers (technicians follow: Contact is
    // Controlled by Parent). Tests don't evaluate criteria-based rules, so add the equivalent share.
    insert new AccountShare(
      AccountId = centerId,
      UserOrGroupId = manager.Id,
      AccountAccessLevel = 'Read',
      CaseAccessLevel = 'None',
      OpportunityAccessLevel = 'None'
    );
    update new Claim__c(
      Id = [SELECT Claim__c FROM Work_Order__c ORDER BY Name LIMIT 1]
      .Claim__c,
      OwnerId = manager.Id
    );

    System.runAs(manager) {
      List<Work_Order__c> visible = DispatchConsoleController.getUnassignedWorkOrders(
        centerId
      );
      Assert.areEqual(
        1,
        visible.size(),
        'Private claims: the manager sees only their own'
      );
      Assert.areEqual(
        2,
        DispatchConsoleController.getTechnicians(centerId).size(),
        'Sees the center\'s technicians'
      );
      DispatchConsoleController.assignTechnician(
        visible[0].Id,
        techId,
        Datetime.now().addDays(1)
      );
    }
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Work_Order__c WHERE Status__c = 'Scheduled'],
      'Saved in user mode'
    );
  }

  @IsTest
  static void partStock_returnsLevelsAndLogsCall() {
    Test.setMock(
      HttpCalloutMock.class,
      ErpCalloutMock.respond(
        200,
        '[{"warehouse":"CHN","on_hand":5,"reserved":2}]'
      )
    );
    Test.startTest();
    List<ErpClient.StockLevel> stock = DispatchConsoleController.getPartStock(
      'TP-1'
    );
    Test.stopTest();

    Assert.areEqual(3, stock[0].available, 'on hand minus reserved');
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Integration_Log__c],
      'Callout logged'
    );
  }

  @IsTest
  static void partStock_erpDown_friendlyErrorAndLog() {
    Test.setMock(
      HttpCalloutMock.class,
      ErpCalloutMock.respond(503, 'unavailable')
    );
    String message;
    Test.startTest();
    try {
      DispatchConsoleController.getPartStock('TP-1');
    } catch (AuraHandledException e) {
      message = e.getMessage();
    }
    Test.stopTest();

    Assert.isTrue(
      message.startsWith('ERP stock check failed'),
      'Readable error: ' + message
    );
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Integration_Log__c],
      'Failed call logged too'
    );
  }
}
