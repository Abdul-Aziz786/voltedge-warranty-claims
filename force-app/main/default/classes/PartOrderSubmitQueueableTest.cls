@IsTest
private class PartOrderSubmitQueueableTest {
    private static final Integer MAX_ATTEMPTS = App_Setting__mdt.getInstance('Default').Max_Callout_Retries__c.intValue();

    @TestSetup
    static void setup() {
        Part__c part = TestDataFactory.part(4200);
        part.ERP_Part_Code__c = 'P-WM-MOTOR';
        insert part;
    }

    private static Part_Order__c newOrder() {
        return new Part_Order__c(Part__c = [SELECT Id FROM Part__c LIMIT 1].Id, Quantity__c = 1, Warehouse__c = 'CHN');
    }

    /** Inserts orders with the mock active; the trigger's queueable runs at stopTest. */
    private static List<Part_Order__c> submit(List<Part_Order__c> orders, ErpCalloutMock mock) {
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        insert orders;
        Test.stopTest();
        return [SELECT Status__c, Retry_Count__c, Order_Ref__c FROM Part_Order__c WHERE Id IN :orders ORDER BY Name];
    }

    @IsTest
    static void insert_erpConfirms_orderConfirmedAndLogged() {
        ErpCalloutMock mock = ErpCalloutMock.respond(200, ErpCalloutMock.orderBody('Confirmed'));
        Part_Order__c po = submit(new List<Part_Order__c>{ newOrder() }, mock)[0];

        Assert.areEqual('Confirmed', po.Status__c, 'ERP status copied');
        Assert.isNotNull(po.Order_Ref__c, 'Idempotency key generated');
        HttpRequest req = mock.requests[0];
        Assert.areEqual('POST', req.getMethod(), 'Method');
        Assert.areEqual('callout:Supabase_ERP/rest/v1/rpc/place_part_order', req.getEndpoint(), 'Uses the Named Credential');
        Map<String, Object> sent = (Map<String, Object>) JSON.deserializeUntyped(req.getBody());
        Assert.areEqual(po.Order_Ref__c, sent.get('p_order_ref'), 'Order ref sent for de-duplication');
        Assert.areEqual('P-WM-MOTOR', sent.get('p_part_code'), 'ERP part code sent');

        Integration_Log__c log = [SELECT Direction__c, Status_Code__c, Attempt__c, Part_Order__c FROM Integration_Log__c];
        Assert.areEqual('Outbound', log.Direction__c, 'Direction');
        Assert.areEqual(200, log.Status_Code__c, 'Status code logged');
        Assert.areEqual(1, log.Attempt__c, 'First attempt');
        Assert.areEqual(po.Id, log.Part_Order__c, 'Log linked to order');
    }

    @IsTest
    static void insert_erpBackorders_orderBackordered() {
        Part_Order__c po = submit(new List<Part_Order__c>{ newOrder() }, ErpCalloutMock.respond(200, ErpCalloutMock.orderBody('Backordered')))[0];
        Assert.areEqual('Backordered', po.Status__c, 'Backorder recorded');
    }

    @IsTest
    static void insert_serverError_staysPendingForRetry() {
        Part_Order__c po = submit(new List<Part_Order__c>{ newOrder() }, ErpCalloutMock.respond(503, '{"message":"unavailable"}'))[0];
        Assert.areEqual('Pending', po.Status__c, '5xx is retried');
        Assert.areEqual(1, po.Retry_Count__c, 'Attempt counted');
    }

    @IsTest
    static void insert_timeout_staysPendingAndLogsError() {
        ErpCalloutMock mock = new ErpCalloutMock();
        mock.timeout = true;
        Part_Order__c po = submit(new List<Part_Order__c>{ newOrder() }, mock)[0];
        Assert.areEqual('Pending', po.Status__c, 'Timeout is retried');
        Assert.isTrue([SELECT Response__c FROM Integration_Log__c].Response__c.contains('timed out'), 'Timeout reason logged');
    }

    @IsTest
    static void insert_lastAttemptFails_markedFailed() {
        Part_Order__c order = newOrder();
        order.Retry_Count__c = MAX_ATTEMPTS - 1;
        Part_Order__c po = submit(new List<Part_Order__c>{ order }, ErpCalloutMock.respond(500, '{}'))[0];
        Assert.areEqual('Failed', po.Status__c, 'No retries left');
        Assert.areEqual(MAX_ATTEMPTS, po.Retry_Count__c, 'All attempts counted');
    }

    @IsTest
    static void insert_badRequest_failsWithoutRetry() {
        Part_Order__c po = submit(new List<Part_Order__c>{ newOrder() }, ErpCalloutMock.respond(400, '{"message":"unknown part"}'))[0];
        Assert.areEqual('Failed', po.Status__c, '4xx is not retried');
    }

    @IsTest
    static void insert_moreThanChunk_processesOneChunkPerRun() {
        List<Part_Order__c> orders = new List<Part_Order__c>();
        for (Integer i = 0; i < 60; i++) {
            orders.add(newOrder());
        }
        ErpCalloutMock mock = ErpCalloutMock.respond(200, ErpCalloutMock.orderBody('Confirmed'));
        submit(orders, mock);
        Assert.areEqual(50, mock.requests.size(), 'One chunk of 50 callouts per run');
        Assert.areEqual(10, [SELECT COUNT() FROM Part_Order__c WHERE Status__c = 'Pending'], 'Rest waits for the chained run');
    }

    @IsTest
    static void insert_noWarehouse_derivedFromServiceCenterRegion() {
        Account center = TestDataFactory.serviceCenter('West');
        Account customer = TestDataFactory.customer();
        insert new List<Account>{ center, customer };
        Product2 p = TestDataFactory.product('Washer');
        insert p;
        Asset a = TestDataFactory.asset(customer.Id, p.Id, Date.today());
        insert a;
        Claim__c c = TestDataFactory.claim(customer.Id, a.Id);
        c.Service_Center__c = center.Id;
        insert c;
        Work_Order__c wo = new Work_Order__c(Claim__c = c.Id);
        insert wo;

        Part_Order__c order = newOrder();
        order.Warehouse__c = null;
        order.Work_Order__c = wo.Id;
        submit(new List<Part_Order__c>{ order }, ErpCalloutMock.respond(200, ErpCalloutMock.orderBody('Confirmed')));
        Assert.areEqual('MUM', [SELECT Warehouse__c FROM Part_Order__c WHERE Id = :order.Id].Warehouse__c, 'West region ships from MUM');
    }

    @IsTest
    static void insert_noWarehouseNoWorkOrder_rejected() {
        Part_Order__c order = newOrder();
        order.Warehouse__c = null;
        Database.SaveResult r = Database.insert(order, false);
        Assert.isFalse(r.isSuccess(), 'Order without a warehouse must be rejected');
        Assert.isTrue(r.getErrors()[0].getMessage().contains('warehouse'), 'Clear error message');
    }

    @IsTest
    static void getStock_parsesLevelsAndAvailable() {
        ErpCalloutMock mock = ErpCalloutMock.respond(200, '[{"warehouse":"CHN","on_hand":5,"reserved":2},{"warehouse":"DEL","on_hand":0,"reserved":0}]');
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        List<ErpClient.StockLevel> levels = new ErpClient().getStock('P-AC-COMP');
        Test.stopTest();

        Assert.areEqual(2, levels.size(), 'One level per warehouse');
        Assert.areEqual(3, levels[0].available, 'Available = on hand - reserved');
        Assert.isTrue(mock.requests[0].getEndpoint().endsWith('part_code=eq.P-AC-COMP'), 'Filters by part code: ' + mock.requests[0].getEndpoint());
    }
}
