/** Announces every work order change so open dispatch consoles refresh without polling. */
public inherited sharing class WorkOrderTriggerHandler extends TriggerHandler {
  protected override void afterInsert(Map<Id, SObject> newRecords) {
    publish(newRecords.keySet(), 'Created');
  }

  protected override void afterUpdate(
    Map<Id, SObject> newRecords,
    Map<Id, SObject> oldRecords
  ) {
    publish(newRecords.keySet(), 'Updated');
  }

  private static void publish(Set<Id> workOrderIds, String change) {
    List<Work_Order_Update__e> events = new List<Work_Order_Update__e>();
    for (Id woId : workOrderIds) {
      events.add(
        new Work_Order_Update__e(Work_Order_Id__c = woId, Change__c = change)
      );
    }
    // A missed refresh is not worth failing the save; log it instead.
    List<Database.SaveResult> results = EventBus.publish(events);
    ErrorLogger.log('WorkOrderTriggerHandler', 'publish', results, events);
  }
}
