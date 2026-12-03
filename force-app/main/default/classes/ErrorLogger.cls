/**
 * Error logging that survives rollbacks.
 *
 * A plain `insert Error_Log__c` is lost when the failing transaction rolls back - exactly when
 * you need the log. So this publishes Log_Event__e (Publish Immediately), which is not rolled
 * back; LogEventTrigger then writes the Error_Log__c rows in its own transaction.
 */
public inherited sharing class ErrorLogger {
  private static final Integer MAX_TEXT = 32000;

  public static void log(
    String className,
    String methodName,
    Exception e,
    Id recordId
  ) {
    publish(
      new List<Log_Event__e>{
        newEvent(
          className,
          methodName,
          e.getTypeName() + ': ' + e.getMessage(),
          e.getStackTraceString(),
          recordId
        )
      }
    );
  }

  /** Logs every failed row of a partial-success DML, e.g. `Database.update(records, false)`. */
  public static void log(
    String className,
    String methodName,
    List<Database.SaveResult> results,
    List<SObject> records
  ) {
    List<Log_Event__e> events = new List<Log_Event__e>();
    for (Integer i = 0; i < results.size(); i++) {
      if (results[i].isSuccess()) {
        continue;
      }
      List<String> errors = new List<String>();
      for (Database.Error err : results[i].getErrors()) {
        errors.add(
          err.getStatusCode() + ': ' + err.getMessage() + ' ' + err.getFields()
        );
      }
      events.add(
        newEvent(
          className,
          methodName,
          String.join(errors, '\n'),
          null,
          records[i].Id
        )
      );
    }
    publish(events);
  }

  /** Called only by LogEventTrigger. */
  public static void persist(List<Log_Event__e> events) {
    List<Error_Log__c> logs = new List<Error_Log__c>();
    for (Log_Event__e e : events) {
      logs.add(
        new Error_Log__c(
          Class__c = e.Class__c,
          Method__c = e.Method__c,
          Message__c = e.Message__c,
          Stack_Trace__c = e.Stack_Trace__c,
          Record_Id__c = e.Record_Id__c,
          User__c = e.User_Id__c,
          Severity__c = 'Error'
        )
      );
    }
    // System mode on purpose: logs must be written whoever caused the error.
    insert as system logs;
  }

  private static Log_Event__e newEvent(
    String className,
    String methodName,
    String message,
    String stackTrace,
    Id recordId
  ) {
    return new Log_Event__e(
      Class__c = className,
      Method__c = methodName,
      Message__c = message?.left(MAX_TEXT),
      Stack_Trace__c = stackTrace?.left(MAX_TEXT),
      Record_Id__c = recordId,
      User_Id__c = UserInfo.getUserId()
    );
  }

  @SuppressWarnings(
    'PMD.AvoidDebugStatements'
  ) // the debug log is the fallback when publishing fails
  private static void publish(List<Log_Event__e> events) {
    if (events.isEmpty()) {
      return;
    }
    if (
      Limits.getPublishImmediateDML() >= Limits.getLimitPublishImmediateDML()
    ) {
      // Logging must never be what fails a transaction: past the limit, the debug log is all we have.
      System.debug(
        LoggingLevel.ERROR,
        'ErrorLogger publish limit reached, dropped: ' + events
      );
      return;
    }
    for (Database.SaveResult r : EventBus.publish(events)) {
      if (!r.isSuccess()) {
        // Nowhere left to log to; the debug log is the last resort.
        System.debug(
          LoggingLevel.ERROR,
          'ErrorLogger publish failed: ' + r.getErrors()
        );
      }
    }
  }
}
