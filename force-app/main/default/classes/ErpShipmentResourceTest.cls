@IsTest
private class ErpShipmentResourceTest {
    private static final String REF = 'ref-shipment-test';

    @TestSetup
    static void setup() {
        Part__c part = TestDataFactory.part(100);
        insert part;
        // Bypass the trigger: no ERP callout wanted while preparing data.
        TriggerHandler.bypass('PartOrderTriggerHandler');
        insert new Part_Order__c(Part__c = part.Id, Quantity__c = 1, Warehouse__c = 'CHN', Order_Ref__c = REF, Status__c = 'Confirmed', Retry_Count__c = 0);
    }

    private static Integer post(String body) {
        RestContext.request = new RestRequest();
        RestContext.request.requestURI = '/services/apexrest/erp/shipment';
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestBody = body == null ? null : Blob.valueOf(body);
        RestContext.response = new RestResponse();
        ErpShipmentResource.receive();
        return RestContext.response.statusCode;
    }

    private static String event(String ref, String status, String tracking) {
        return JSON.serialize(new Map<String, Object>{ 'order_ref' => ref, 'status' => status, 'tracking_number' => tracking, 'carrier' => 'BlueDart' });
    }

    private static Part_Order__c order() {
        return [SELECT Status__c, Tracking_Number__c FROM Part_Order__c WHERE Order_Ref__c = :REF];
    }

    private static User integrationUser() {
        return TestDataFactory.userWithPermissionSets(new List<String>{ 'VoltEdge_ERP_Integration' });
    }

    @IsTest
    static void shipped_asIntegrationUser_updatesOrderAndLogs() {
        Integer code;
        System.runAs(integrationUser()) {
            code = post(event(REF, 'Shipped', 'VE123'));
        }
        Assert.areEqual(200, code, 'Accepted: ' + RestContext.response.responseBody?.toString());
        Assert.areEqual('Shipped', order().Status__c, 'Status updated');
        Assert.areEqual('VE123', order().Tracking_Number__c, 'Tracking stored');
        Integration_Log__c log = [SELECT Direction__c, Status_Code__c, Part_Order__c FROM Integration_Log__c];
        Assert.areEqual('Inbound', log.Direction__c, 'Inbound log');
        Assert.areEqual(200, log.Status_Code__c, 'Status code logged');
        Assert.isNotNull(log.Part_Order__c, 'Linked to the order');
    }

    @IsTest
    static void sameEventTwice_secondIsNoOp() {
        System.runAs(integrationUser()) {
            post(event(REF, 'Shipped', 'VE123'));
            Assert.areEqual(200, post(event(REF, 'Shipped', 'VE999')), 'Duplicate delivery is accepted');
        }
        Assert.areEqual('VE123', order().Tracking_Number__c, 'Duplicate must not change the order');
    }

    @IsTest
    static void shippedAfterDelivered_rejectedAsStale() {
        System.runAs(integrationUser()) {
            post(event(REF, 'Delivered', 'VE123'));
            Assert.areEqual(409, post(event(REF, 'Shipped', 'VE123')), 'Out-of-order event');
        }
        Assert.areEqual('Delivered', order().Status__c, 'Status never moves backwards');
    }

    @IsTest
    static void unknownOrderRef_returns404() {
        Assert.areEqual(404, post(event('no-such-ref', 'Shipped', 'VE1')), 'Unknown order');
    }

    @IsTest
    static void invalidPayloads_return400() {
        Assert.areEqual(400, post('{not json'), 'Malformed JSON');
        Assert.areEqual(400, post(event(REF, 'Lost', 'VE1')), 'Unsupported status');
        Assert.areEqual(400, post(null), 'Empty body');
        Assert.areEqual('Confirmed', order().Status__c, 'Rejected events change nothing');
        Assert.areEqual(3, [SELECT COUNT() FROM Integration_Log__c WHERE Status_Code__c = 400], 'Every rejected call is logged');
    }

    @IsTest
    static void userWithoutIntegrationPermission_cannotSeeOrders() {
        User agent = TestDataFactory.userWithPermissionSets(new List<String>{ 'VoltEdge_Support_Agent' });
        Integer code;
        System.runAs(agent) {
            code = post(event(REF, 'Shipped', 'VE1'));
        }
        Assert.areNotEqual(200, code, 'Only the integration permission set may update shipments');
        Assert.areEqual('Confirmed', order().Status__c, 'Order unchanged');
    }
}
