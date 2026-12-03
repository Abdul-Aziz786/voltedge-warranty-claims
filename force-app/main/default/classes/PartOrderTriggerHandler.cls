/**
 * Before insert: gives each Part Order its idempotency key (Order_Ref__c), Pending status and a warehouse.
 * After insert: sends Pending orders to the ERP asynchronously (callouts are not allowed in triggers).
 */
public inherited sharing class PartOrderTriggerHandler extends TriggerHandler {
    // shortcut: region -> warehouse is fixed in code; move to custom metadata if warehouses change.
    private static final Map<String, String> WAREHOUSE_BY_REGION = new Map<String, String>{
        'South' => 'CHN',
        'North' => 'DEL',
        'East' => 'DEL',
        'West' => 'MUM'
    };

    protected override void beforeInsert(List<SObject> newRecords) {
        List<Part_Order__c> orders = (List<Part_Order__c>) newRecords;
        Set<Id> workOrderIds = new Set<Id>();
        for (Part_Order__c po : orders) {
            po.Order_Ref__c = po.Order_Ref__c ?? UUID.randomUUID().toString();
            po.Status__c = po.Status__c ?? 'Pending';
            po.Retry_Count__c = po.Retry_Count__c ?? 0;
            if (po.Warehouse__c == null && po.Work_Order__c != null) {
                workOrderIds.add(po.Work_Order__c);
            }
        }

        Map<Id, Work_Order__c> workOrders = new Map<Id, Work_Order__c>();
        if (!workOrderIds.isEmpty()) {
            workOrders = new Map<Id, Work_Order__c>(
                [SELECT Id, Claim__r.Service_Center__r.Region__c FROM Work_Order__c WHERE Id IN :workOrderIds WITH SYSTEM_MODE]
            );
        }
        for (Part_Order__c po : orders) {
            if (po.Warehouse__c == null) {
                po.Warehouse__c = WAREHOUSE_BY_REGION.get(workOrders.get(po.Work_Order__c)?.Claim__r?.Service_Center__r?.Region__c);
            }
            if (po.Warehouse__c == null) {
                po.Warehouse__c.addError('Choose a warehouse: it could not be derived from the work order\'s service center region.');
            }
        }
    }

    protected override void afterInsert(Map<Id, SObject> newRecords) {
        Set<Id> pending = new Set<Id>();
        for (Part_Order__c po : (List<Part_Order__c>) newRecords.values()) {
            if (po.Status__c == 'Pending') {
                pending.add(po.Id);
            }
        }
        if (!pending.isEmpty()) {
            System.enqueueJob(new PartOrderSubmitQueueable(pending));
        }
    }
}
