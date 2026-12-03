/**
 * Freezes the part price on the work order line at insert time. The Work Order's Parts_Cost__c
 * roll-up sums Line_Cost__c, and roll-ups cannot sum cross-object formulas, so the price is copied.
 */
public inherited sharing class WorkOrderPartTriggerHandler extends TriggerHandler {
    protected override void beforeInsert(List<SObject> newRecords) {
        Set<Id> partIds = new Set<Id>();
        for (Work_Order_Part__c line : (List<Work_Order_Part__c>) newRecords) {
            if (line.Unit_Cost__c == null) {
                partIds.add(line.Part__c);
            }
        }
        if (partIds.isEmpty()) {
            return;
        }
        Map<Id, Part__c> parts = new Map<Id, Part__c>([SELECT Id, Unit_Cost__c FROM Part__c WHERE Id IN :partIds WITH SYSTEM_MODE]);
        for (Work_Order_Part__c line : (List<Work_Order_Part__c>) newRecords) {
            if (line.Unit_Cost__c == null) {
                line.Unit_Cost__c = parts.get(line.Part__c)?.Unit_Cost__c;
            }
        }
    }
}
