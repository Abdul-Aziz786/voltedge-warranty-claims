/**
 * Attached by each Queueable at the start of execute(). An uncaught exception (e.g. a limit) kills the job without
 * running its own error handling; this logs it so the failure shows up in Error_Log__c instead of only in Apex Jobs.
 */
public inherited sharing class AsyncFailureFinalizer implements Finalizer {
  private final String className;

  public AsyncFailureFinalizer(String className) {
    this.className = className;
  }

  public void execute(FinalizerContext ctx) {
    if (ctx.getResult() == ParentJobResult.UNHANDLED_EXCEPTION) {
      ErrorLogger.log(
        className,
        'execute (job ' + ctx.getAsyncApexJobId() + ')',
        ctx.getException(),
        null
      );
    }
  }
}
