trigger WorkOrderTrigger on Work_Order__c(
  before insert,
  before update,
  before delete,
  after insert,
  after update,
  after delete,
  after undelete
) {
  new WorkOrderTriggerHandler().run();
}
