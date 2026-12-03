trigger WorkOrderPartTrigger on Work_Order_Part__c(before insert, before update, before delete, after insert, after update, after delete, after undelete) {
    new WorkOrderPartTriggerHandler().run();
}
