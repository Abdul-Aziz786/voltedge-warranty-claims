trigger PartOrderTrigger on Part_Order__c(before insert, before update, before delete, after insert, after update, after delete, after undelete) {
    new PartOrderTriggerHandler().run();
}
