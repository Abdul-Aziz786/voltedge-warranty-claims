@IsTest
private class ErrorLoggerTest {
  @IsTest
  static void log_exception_createsErrorLog() {
    Test.startTest();
    try {
      Integer zero = 0;
      Assert.fail('Expected MathException, got ' + (1 / zero));
    } catch (MathException e) {
      ErrorLogger.log(
        'ErrorLoggerTest',
        'log_exception_createsErrorLog',
        e,
        null
      );
    }
    Test.stopTest(); // delivers the platform event

    Error_Log__c log = [
      SELECT
        Class__c,
        Method__c,
        Message__c,
        Stack_Trace__c,
        User__c,
        Severity__c
      FROM Error_Log__c
    ];
    Assert.areEqual('ErrorLoggerTest', log.Class__c, 'Class should be stored');
    Assert.areEqual(
      'log_exception_createsErrorLog',
      log.Method__c,
      'Method should be stored'
    );
    Assert.isTrue(
      log.Message__c.startsWith('System.MathException'),
      'Message should include exception type: ' + log.Message__c
    );
    Assert.areEqual(
      UserInfo.getUserId(),
      log.User__c,
      'User who hit the error should be stored'
    );
    Assert.areEqual('Error', log.Severity__c, 'Severity should be Error');
  }

  @IsTest
  static void log_transactionRolledBack_logStillSaved() {
    Part__c part = TestDataFactory.part(10);
    Savepoint sp = Database.setSavepoint();
    insert part;
    ErrorLogger.log(
      'ErrorLoggerTest',
      'rollback',
      new DmlException('failed after insert'),
      part.Id
    );
    Database.rollback(sp);

    Test.getEventBus().deliver();

    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Part__c],
      'Business data should be rolled back'
    );
    Error_Log__c log = [SELECT Record_Id__c, Message__c FROM Error_Log__c];
    Assert.areEqual(part.Id, log.Record_Id__c, 'Log must survive the rollback');
  }

  @IsTest
  static void log_saveResults_logsOnlyFailedRows() {
    Part__c good = TestDataFactory.part(10);
    Part__c bad = TestDataFactory.part(10);
    bad.ERP_Part_Code__c = good.ERP_Part_Code__c; // unique field -> DUPLICATE_VALUE
    List<Part__c> parts = new List<Part__c>{ good, bad };

    Test.startTest();
    List<Database.SaveResult> results = Database.insert(parts, false);
    ErrorLogger.log('ErrorLoggerTest', 'partial', results, parts);
    Test.stopTest();

    List<Error_Log__c> logs = [SELECT Message__c FROM Error_Log__c];
    Assert.areEqual(1, logs.size(), 'Only the failed row should be logged');
    Assert.isTrue(
      logs[0].Message__c.contains('DUPLICATE_VALUE'),
      'Status code should be logged: ' + logs[0].Message__c
    );
  }

  @IsTest
  static void log_allRowsSucceed_publishesNothing() {
    List<Part__c> parts = new List<Part__c>{ TestDataFactory.part(10) };
    Test.startTest();
    ErrorLogger.log(
      'ErrorLoggerTest',
      'none',
      Database.insert(parts, false),
      parts
    );
    Test.stopTest();
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Error_Log__c],
      'No log expected when every row succeeds'
    );
  }

  @IsTest
  static void log_pastPublishLimit_neverThrows() {
    Integer max = Limits.getLimitPublishImmediateDML();
    Test.startTest();
    for (Integer i = 0; i < max + 10; i++) {
      ErrorLogger.log(
        'ErrorLoggerTest',
        'loop',
        new DmlException('Row ' + i),
        null
      );
    }
    Integer used = Limits.getPublishImmediateDML();
    Test.stopTest();
    Assert.areEqual(
      max,
      used,
      'Logs up to the limit, then stops instead of failing the transaction'
    );
    Assert.areEqual(
      max,
      [SELECT COUNT() FROM Error_Log__c],
      'Every published log is saved'
    );
  }
}
