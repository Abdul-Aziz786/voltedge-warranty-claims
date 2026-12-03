trigger LogEventTrigger on Log_Event__e(after insert) {
    ErrorLogger.persist(Trigger.new);
}
