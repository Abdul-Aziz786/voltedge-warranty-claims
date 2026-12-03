/**
 * Sends Pending Part Orders to the ERP and records the outcome.
 *  - Success: Status = ERP status (Confirmed / Backordered).
 *  - Retryable failure (timeout, 408, 429, 5xx): Retry_Count__c + 1, stays Pending, retried later with
 *    exponential backoff (2, 4, 8 minutes) until App_Setting__mdt.Max_Callout_Retries__c, then Failed.
 *  - Non-retryable failure (other 4xx): Failed at once.
 * Retrying is safe because the ERP de-duplicates on Order_Ref__c.
 * Order of work per run: all callouts, then all DML (Salesforce rejects callouts after pending DML).
 */
public inherited sharing class PartOrderSubmitQueueable implements Queueable, Database.AllowsCallouts {
    @TestVisible
    private static Integer chunkSize = 50; // well below the 100-callouts-per-transaction limit
    private static final Integer MAX_DELAY_MINUTES = 10; // platform maximum for a delayed queueable

    private final Set<Id> orderIds;

    public PartOrderSubmitQueueable(Set<Id> orderIds) {
        this.orderIds = orderIds;
    }

    public void execute(QueueableContext ctx) {
        Integer maxAttempts = App_Setting__mdt.getInstance('Default')?.Max_Callout_Retries__c?.intValue() ?? 3;
        List<Part_Order__c> orders = [
            SELECT Id, Order_Ref__c, Quantity__c, Warehouse__c, Work_Order__c, Retry_Count__c, Part__r.ERP_Part_Code__c
            FROM Part_Order__c
            WHERE Id IN :orderIds AND Status__c = 'Pending'
            WITH SYSTEM_MODE
            LIMIT :chunkSize
        ];

        ErpClient erp = new ErpClient();
        Set<Id> retryLater = new Set<Id>();
        Integer highestAttempt = 0;
        for (Part_Order__c po : orders) {
            Integer attempt = po.Retry_Count__c.intValue() + 1;
            try {
                po.Status__c = erp.placeOrder(po, po.Part__r.ERP_Part_Code__c, attempt).status;
            } catch (ErpClient.ErpException e) {
                po.Retry_Count__c = attempt;
                if (e.retryable && attempt < maxAttempts) {
                    retryLater.add(po.Id);
                    highestAttempt = Math.max(highestAttempt, attempt);
                } else {
                    po.Status__c = 'Failed';
                }
            }
        }

        // Callouts finished: now it is safe to write.
        insert as system erp.takeLogs();
        ErrorLogger.log('PartOrderSubmitQueueable', 'execute', Database.update(orders, false, AccessLevel.SYSTEM_MODE), orders);

        Set<Id> notReached = new Set<Id>(orderIds);
        notReached.removeAll(new Map<Id, Part_Order__c>(orders).keySet());
        if (orders.size() < chunkSize) {
            notReached.clear(); // the query returned everything still Pending
        }
        chainNext(notReached, retryLater, highestAttempt);
    }

    private static void chainNext(Set<Id> notReached, Set<Id> retryLater, Integer highestAttempt) {
        if (Test.isRunningTest() || (notReached.isEmpty() && retryLater.isEmpty())) {
            return; // tests cannot chain queueables
        }
        Set<Id> next = new Set<Id>(notReached);
        next.addAll(retryLater);
        // Unprocessed orders go now; a pure retry waits 2^attempt minutes.
        Integer delay = notReached.isEmpty() ? Math.min(MAX_DELAY_MINUTES, Math.pow(2, highestAttempt).intValue()) : 0;
        System.enqueueJob(new PartOrderSubmitQueueable(next), delay);
    }
}
