/**
 * Builds valid test records. Methods return UNSAVED records so each test controls when DML happens
 * (and can build 200 of them for bulk tests). Only the user methods insert, because they
 * must avoid mixed-DML errors.
 */
@IsTest
public class TestDataFactory {
  private static Integer counter = 0;
  // Static state resets between @TestSetup and each test method, so a plain counter would repeat
  // values already used by setup records and break unique fields. A random prefix per transaction prevents that.
  private static final String RUN = EncodingUtil.convertToHex(
      Crypto.generateAesKey(128)
    )
    .left(6);

  private static String nextId() {
    counter++;
    return RUN + counter;
  }

  public static Account serviceCenter(String region) {
    return new Account(
      Name = 'Test Center ' + nextId(),
      RecordTypeId = recordTypeId(Account.SObjectType, 'Service_Center'),
      Region__c = region,
      Max_Open_Work_Orders__c = 10,
      Open_Work_Orders__c = 0,
      Active_Partner__c = true
    );
  }

  public static Account customer() {
    String n = nextId();
    return new Account(
      FirstName = 'Test',
      LastName = 'Customer ' + n,
      PersonEmail = 'customer' + n + '@example.com',
      RecordTypeId = recordTypeId(Account.SObjectType, 'PersonAccount')
    );
  }

  public static Contact technician(Id serviceCenterId, String skills) {
    return new Contact(
      FirstName = 'Test',
      LastName = 'Technician ' + nextId(),
      AccountId = serviceCenterId,
      RecordTypeId = recordTypeId(Contact.SObjectType, 'Technician'),
      Skills__c = skills,
      Active__c = true,
      Max_Daily_Jobs__c = 4
    );
  }

  public static Product2 product(String family) {
    String n = nextId();
    return new Product2(
      Name = 'Test ' + family + ' ' + n,
      Family = family,
      Model_Code__c = 'TM-' + n,
      IsActive = true
    );
  }

  public static Asset asset(Id customerId, Id productId, Date purchaseDate) {
    String serial = 'TSN-' + nextId();
    return new Asset(
      Name = 'Test Unit',
      AccountId = customerId,
      Product2Id = productId,
      SerialNumber = serial,
      Serial_Key__c = serial,
      PurchaseDate = purchaseDate
    );
  }

  public static Claim__c claim(Id customerId, Id assetId) {
    return new Claim__c(
      Customer__c = customerId,
      Asset__c = assetId,
      Fault_Category__c = 'Not Cooling',
      Status__c = 'New',
      Priority__c = 'Medium',
      Postal_Code__c = '600001'
    );
  }

  public static Part__c part(Decimal unitCost) {
    String n = nextId();
    return new Part__c(
      Name = 'Test Part ' + n,
      ERP_Part_Code__c = 'TP-' + n,
      Unit_Cost__c = unitCost
    );
  }

  /** Inserts a Standard User with the given permission sets, for System.runAs tests. */
  public static User userWithPermissionSets(List<String> permissionSetNames) {
    return insertUser('Standard User', null, permissionSetNames, null);
  }

  /**
   * Partner Community user for a service center (enables the account as a partner first). Run as
   * portalAccountOwner(): a portal account's owner must have a role.
   */
  public static User partnerUser(
    Id serviceCenterId,
    List<String> permissionSetNames
  ) {
    update new Account(Id = serviceCenterId, IsPartner = true);
    Contact staff = technician(serviceCenterId, 'AC;Washer;Refrigerator');
    insert staff;
    return insertUser(
      'Partner Community User',
      staff.Id,
      permissionSetNames,
      null
    );
  }

  /** Customer Community user for a Person Account customer. */
  public static User customerUser(
    Id personAccountId,
    List<String> permissionSetNames
  ) {
    Id contactId = [
      SELECT PersonContactId
      FROM Account
      WHERE Id = :personAccountId
    ]
    .PersonContactId;
    return insertUser(
      'Customer Community User',
      contactId,
      permissionSetNames,
      null
    );
  }

  /**
   * An admin with the Service Operations Director role (partner roles are created beneath the account owner's role). Portal accounts need an owner with a role, so tests that create partner or
   * customer users run their setup as this user: System.runAs(TestDataFactory.portalAccountOwner()) { ... }
   */
  public static User portalAccountOwner() {
    return insertUser(
      'System Administrator',
      null,
      new List<String>{ 'VoltEdge_Admin' },
      [
        SELECT Id
        FROM UserRole
        WHERE DeveloperName = 'VE_Service_Operations_Director'
      ]
      .Id
    );
  }

  private static User insertUser(
    String profileName,
    Id contactId,
    List<String> permissionSetNames,
    Id roleId
  ) {
    String n = nextId() + '.' + Datetime.now().getTime();
    User u = new User(
      ProfileId = [SELECT Id FROM Profile WHERE Name = :profileName]
      .Id,
      ContactId = contactId,
      UserRoleId = roleId,
      LastName = 'Test User ' + n,
      Alias = 'tu' + n.right(6),
      Email = 'testuser' + n + '@example.com',
      Username = 'testuser' + n + '@voltedge.test',
      TimeZoneSidKey = 'Asia/Kolkata',
      LocaleSidKey = 'en_IN',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    List<PermissionSet> sets = [
      SELECT Id
      FROM PermissionSet
      WHERE Name IN :permissionSetNames
    ];
    Assert.areEqual(
      permissionSetNames.size(),
      sets.size(),
      'Unknown permission set in ' + permissionSetNames
    );

    // Setup objects (User, PermissionSetAssignment) need their own runAs block to avoid MIXED_DML_OPERATION.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert u;
      List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
      for (PermissionSet ps : sets) {
        assignments.add(
          new PermissionSetAssignment(
            AssigneeId = u.Id,
            PermissionSetId = ps.Id
          )
        );
      }
      insert assignments;
    }
    return u;
  }

  private static Id recordTypeId(SObjectType sot, String developerName) {
    return sot.getDescribe()
      .getRecordTypeInfosByDeveloperName()
      .get(developerName)
      .getRecordTypeId();
  }
}
