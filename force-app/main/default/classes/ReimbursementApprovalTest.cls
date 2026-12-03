/**
 * Reimbursement lifecycle, all declarative: Reimbursement_Auto_Approve (before save), Reimbursement_Submit_For_Approval
 * (after save), the Reimbursement_Approval process and the Reimbursement__c validation rules. Partners submit; the test
 * runner (an admin) answers the approval steps.
 */
@IsTest
private class ReimbursementApprovalTest {
  private static final Decimal AUTO_LIMIT = App_Setting__mdt.getInstance(
      'Default'
    )
    .Reimbursement_Auto_Approve_Limit__c;

  @TestSetup
  static void setup() {
    System.runAs(TestDataFactory.portalAccountOwner()) {
      Account north = TestDataFactory.serviceCenter('South');
      north.Name = 'North Partner';
      Account other = TestDataFactory.serviceCenter('South');
      other.Name = 'Other Center';
      insert new List<Account>{ north, other };
      insert new Service_Area__c(
        Service_Center__c = north.Id,
        Postal_Code__c = '600001'
      );
      TestDataFactory.partnerUser(
        north.Id,
        new List<String>{ 'VoltEdge_Technician' }
      );
      Account customer = TestDataFactory.customer();
      insert customer;
      Product2 ac = TestDataFactory.product('AC');
      insert ac;
      Asset unit = TestDataFactory.asset(customer.Id, ac.Id, Date.today());
      insert unit;
      insert TestDataFactory.claim(customer.Id, unit.Id); // routes to North and opens a work order
      Work_Order__c wo = [SELECT Id FROM Work_Order__c LIMIT 1];
      wo.Status__c = 'Completed';
      update wo;
    }
  }

  private static User partner() {
    return [
      SELECT Id
      FROM User
      WHERE Contact.Account.Name = 'North Partner' AND IsActive = TRUE
      LIMIT 1
    ];
  }

  private static Reimbursement__c reimbursement(Decimal labor, String status) {
    return new Reimbursement__c(
      Work_Order__c = [SELECT Id FROM Work_Order__c LIMIT 1]
      .Id,
      Service_Center__c = [SELECT Id FROM Account WHERE Name = 'North Partner']
      .Id,
      Labor_Amount__c = labor,
      Parts_Amount__c = 0,
      Status__c = status
    );
  }

  private static String status(Id reimbursementId) {
    return [SELECT Status__c FROM Reimbursement__c WHERE Id = :reimbursementId]
    .Status__c;
  }

  private static ProcessInstanceWorkitem pendingStep(Id reimbursementId) {
    return [
      SELECT Id, ActorId
      FROM ProcessInstanceWorkitem
      WHERE ProcessInstance.TargetObjectId = :reimbursementId
    ];
  }

  private static Id queueId(String developerName) {
    return [
      SELECT Id
      FROM Group
      WHERE Type = 'Queue' AND DeveloperName = :developerName
    ]
    .Id;
  }

  private static void answer(Id reimbursementId, String action) {
    Approval.ProcessWorkitemRequest req = new Approval.ProcessWorkitemRequest();
    req.setWorkitemId(pendingStep(reimbursementId).Id);
    req.setAction(action);
    Assert.isTrue(
      Approval.process(req).isSuccess(),
      action + ' should succeed'
    );
  }

  private static String saveError(Reimbursement__c r) {
    try {
      upsert r;
    } catch (DmlException e) {
      return e.getDmlType(0) + ' ' + e.getDmlMessage(0);
    }
    return null;
  }

  @IsTest
  static void submit_atLimit_autoApprovedWithoutApproval() {
    Reimbursement__c r = reimbursement(AUTO_LIMIT, 'Submitted');
    Test.startTest();
    System.runAs(partner()) {
      insert r;
    }
    Test.stopTest();
    Assert.areEqual('Auto-Approved', status(r.Id), 'At the limit: auto');
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM ProcessInstance WHERE TargetObjectId = :r.Id],
      'No approval process for small amounts'
    );
  }

  @IsTest
  static void submit_overLimit_regionalManagerThenFinanceApprove() {
    Reimbursement__c r = reimbursement(AUTO_LIMIT + 1, 'Submitted');
    Test.startTest();
    System.runAs(partner()) {
      insert r;
    }
    Assert.areEqual('Pending Approval', status(r.Id), 'Over limit: approval');
    Assert.areEqual(
      queueId('Regional_Service_Managers'),
      pendingStep(r.Id).ActorId,
      'Step 1: Regional Manager queue'
    );

    answer(r.Id, 'Approve');
    Assert.areEqual(
      queueId('Finance_Approvers'),
      pendingStep(r.Id).ActorId,
      'Step 2: Finance queue'
    );
    Assert.areEqual(
      'Pending Approval',
      status(r.Id),
      'Not approved yet after step 1'
    );

    answer(r.Id, 'Approve');
    Test.stopTest();
    Assert.areEqual('Approved', status(r.Id), 'Both steps approved');
    String error;
    System.runAs(partner()) {
      error = saveError(new Reimbursement__c(Id = r.Id, Labor_Amount__c = 1));
    }
    Assert.isNotNull(error, 'Approved amounts stay locked');
  }

  @IsTest
  static void rejectedByRegionalManager_partnerLowersAndResubmits() {
    Reimbursement__c r = reimbursement(AUTO_LIMIT + 1, 'Submitted');
    User p = partner();
    System.runAs(p) {
      insert r;
    }
    Test.startTest();
    answer(r.Id, 'Reject');
    Assert.areEqual('Rejected', status(r.Id), 'Rejected at step 1');

    System.runAs(p) {
      update new Reimbursement__c(
        Id = r.Id,
        Labor_Amount__c = AUTO_LIMIT - 1,
        Status__c = 'Submitted'
      );
    }
    Test.stopTest();
    Assert.areEqual('Auto-Approved', status(r.Id), 'Corrected amount');
  }

  @IsTest
  static void partnerSetsAutoApprovedOverLimit_sentForApproval() {
    Reimbursement__c r = reimbursement(AUTO_LIMIT * 10, 'Auto-Approved');
    System.runAs(partner()) {
      insert r;
    }
    Assert.areEqual(
      'Pending Approval',
      status(r.Id),
      'The flow decides auto-approval, not the user'
    );
  }

  @IsTest
  static void partnerApprovesOwnReimbursement_blocked() {
    Reimbursement__c r = reimbursement(100, 'Draft');
    String error;
    System.runAs(partner()) {
      insert r;
      r.Status__c = 'Approved';
      error = saveError(r);
    }
    Assert.isTrue(
      error?.startsWith('FIELD_CUSTOM_VALIDATION_EXCEPTION'),
      'Partner_Status_Changes: ' + error
    );
  }

  @IsTest
  static void autoApproved_partnerRaisesAmount_blocked() {
    Reimbursement__c r = reimbursement(100, 'Submitted');
    String error;
    System.runAs(partner()) {
      insert r;
      r.Labor_Amount__c = AUTO_LIMIT * 10;
      error = saveError(r);
    }
    Assert.isTrue(
      error?.contains('Draft or Rejected'),
      'Amounts_Locked_After_Submit: ' + error
    );
  }

  @IsTest
  static void workOrderNotCompleted_cannotSubmit() {
    update new Work_Order__c(
      Id = [SELECT Id FROM Work_Order__c LIMIT 1]
      .Id,
      Status__c = 'In Progress'
    );
    String error;
    System.runAs(partner()) {
      error = saveError(reimbursement(100, 'Submitted'));
    }
    Assert.isTrue(
      error?.contains('completed'),
      'Work_Order_Must_Be_Completed: ' + error
    );
  }

  @IsTest
  static void centerNotOnClaim_blocked() {
    Reimbursement__c r = reimbursement(100, 'Draft');
    r.Service_Center__c = [SELECT Id FROM Account WHERE Name = 'Other Center']
    .Id;
    Assert.isTrue(
      saveError(r)?.contains('assigned to the work order'),
      'Center_Must_Match_Claim'
    );
  }

  @IsTest
  static void bulk200_underLimit_allAutoApproved() {
    Reimbursement__c template = reimbursement(10, 'Submitted');
    List<Reimbursement__c> rs = new List<Reimbursement__c>();
    for (Integer i = 0; i < 200; i++) {
      rs.add(template.clone());
    }
    Test.startTest();
    System.runAs(partner()) {
      insert rs;
    }
    Test.stopTest();
    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Reimbursement__c WHERE Status__c = 'Auto-Approved'],
      'Flow is bulk-safe'
    );
  }
}
