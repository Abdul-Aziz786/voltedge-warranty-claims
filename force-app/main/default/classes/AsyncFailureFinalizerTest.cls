@IsTest
private class AsyncFailureFinalizerTest {
  private class Context implements FinalizerContext {
    private final ParentJobResult result;
    private final Exception error;
    Context(ParentJobResult result, Exception error) {
      this.result = result;
      this.error = error;
    }
    public Id getAsyncApexJobId() {
      return null;
    }
    public ParentJobResult getResult() {
      return result;
    }
    public Exception getException() {
      return error;
    }
    public String getRequestId() {
      return 'test';
    }
  }

  @IsTest
  static void unhandledException_logged() {
    Test.startTest();
    new AsyncFailureFinalizer('SomeQueueable')
      .execute(
        new Context(
          ParentJobResult.UNHANDLED_EXCEPTION,
          new DmlException('Boom')
        )
      );
    Test.stopTest();
    Test.getEventBus().deliver();
    Error_Log__c log = [SELECT Class__c, Message__c FROM Error_Log__c];
    Assert.areEqual(
      'SomeQueueable',
      log.Class__c,
      'Logged under the queueable'
    );
    Assert.isTrue(log.Message__c.contains('Boom'), log.Message__c);
  }

  @IsTest
  static void success_logsNothing() {
    Test.startTest();
    new AsyncFailureFinalizer('SomeQueueable')
      .execute(new Context(ParentJobResult.SUCCESS, null));
    Test.stopTest();
    Test.getEventBus().deliver();
    Assert.areEqual(0, [SELECT COUNT() FROM Error_Log__c], 'Nothing to log');
  }
}
