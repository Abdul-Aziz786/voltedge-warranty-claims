/**
 * Callouts to the Supabase ERP through the Supabase_ERP Named Credential (no endpoint or key in code).
 *
 * Every call is recorded in an Integration_Log__c held in memory. Salesforce forbids a callout after
 * uncommitted DML in the same transaction, so callers make all callouts first, then insert takeLogs().
 * Failures throw ErpException with `retryable` set: timeouts, 408, 429 and 5xx are worth retrying;
 * other 4xx mean the request itself is wrong and retrying would fail the same way.
 */
public inherited sharing class ErpClient {
    private static final String BASE = 'callout:Supabase_ERP';
    private static final Integer TIMEOUT_MS = 20000;
    private static final Integer MAX_LOG_TEXT = 32000;

    private final List<Integration_Log__c> logs = new List<Integration_Log__c>();

    public class ErpException extends Exception {
        public Boolean retryable = false;
        public Integer statusCode;
    }

    public class OrderResult {
        public String order_ref;
        public String status;
        public String warehouse;
        public Integer available;
        public Boolean replayed;
    }

    public class StockLevel {
        @AuraEnabled
        public String warehouse;
        @AuraEnabled
        public Integer on_hand;
        @AuraEnabled
        public Integer reserved;
        @AuraEnabled
        public Integer available {
            get {
                return on_hand - reserved;
            }
        }
    }

    /** Places (or replays, if order_ref already exists) an order in the ERP. */
    public OrderResult placeOrder(Part_Order__c order, String partCode, Integer attempt) {
        String body = JSON.serialize(
            new Map<String, Object>{
                'p_order_ref' => order.Order_Ref__c,
                'p_part_code' => partCode,
                'p_quantity' => order.Quantity__c?.intValue(),
                'p_warehouse' => order.Warehouse__c,
                'p_sf_work_order_id' => order.Work_Order__c
            }
        );
        HttpResponse res = send('POST', '/rest/v1/rpc/place_part_order', body, order.Id, attempt);
        return (OrderResult) JSON.deserialize(res.getBody(), OrderResult.class);
    }

    public List<StockLevel> getStock(String partCode) {
        String path = '/rest/v1/stock?select=warehouse,on_hand,reserved&order=warehouse&part_code=eq.' + EncodingUtil.urlEncode(partCode, 'UTF-8');
        HttpResponse res = send('GET', path, null, null, 1);
        return (List<StockLevel>) JSON.deserialize(res.getBody(), List<StockLevel>.class);
    }

    /** Logs of every call made so far; insert them after the last callout of the transaction. */
    public List<Integration_Log__c> takeLogs() {
        List<Integration_Log__c> taken = logs.clone();
        logs.clear();
        return taken;
    }

    private HttpResponse send(String method, String path, String body, Id partOrderId, Integer attempt) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(BASE + path);
        req.setMethod(method);
        req.setTimeout(TIMEOUT_MS);
        req.setHeader('Accept', 'application/json');
        if (body != null) {
            req.setHeader('Content-Type', 'application/json');
            req.setBody(body);
        }
        Integration_Log__c log = new Integration_Log__c(
            Endpoint__c = (method + ' ' + path).left(255),
            Direction__c = 'Outbound',
            Request__c = body,
            Part_Order__c = partOrderId,
            Attempt__c = attempt
        );
        logs.add(log);

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            log.Response__c = e.getMessage().left(MAX_LOG_TEXT);
            throw failure('ERP unreachable: ' + e.getMessage(), null, true);
        }
        Integer code = res.getStatusCode();
        log.Status_Code__c = code;
        log.Response__c = res.getBody()?.left(MAX_LOG_TEXT);
        if (code >= 200 && code < 300) {
            return res;
        }
        throw failure('ERP returned ' + code + ': ' + res.getBody()?.left(500), code, code == 408 || code == 429 || code >= 500);
    }

    private static ErpException failure(String message, Integer statusCode, Boolean retryable) {
        ErpException e = new ErpException(message);
        e.statusCode = statusCode;
        e.retryable = retryable;
        return e;
    }
}
