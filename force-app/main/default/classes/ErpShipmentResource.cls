/**
 * Inbound endpoint the ERP calls when a part order ships or is delivered.
 *   POST /services/apexrest/erp/shipment
 *   {"order_ref": "...", "status": "Shipped" | "Delivered", "tracking_number": "...", "carrier": "..."}
 *
 * Responses: 200 updated / already applied, 400 bad payload, 404 unknown order_ref,
 *            409 stale event (e.g. "Shipped" arriving after "Delivered"), 500 unexpected error.
 * Webhooks can arrive twice or out of order, so status only moves forward and repeats are no-ops.
 * Runs as the dedicated integration user; the order lookup is in user mode (VoltEdge_ERP_Integration).
 */
@RestResource(urlMapping='/erp/shipment')
global with sharing class ErpShipmentResource {
    private static final Map<String, Integer> PROGRESS = new Map<String, Integer>{
        'Pending' => 0,
        'Sent' => 0,
        'Failed' => 0,
        'Backordered' => 1,
        'Confirmed' => 1,
        'Shipped' => 2,
        'Delivered' => 3
    };
    private static final Set<String> ACCEPTED = new Set<String>{ 'Shipped', 'Delivered' };

    private class ShipmentEvent {
        String order_ref;
        String status;
        String tracking_number;
    }

    private class Outcome {
        Integer statusCode;
        String result;
        Id partOrderId;
        Outcome(Integer statusCode, String result, Id partOrderId) {
            this.statusCode = statusCode;
            this.result = result;
            this.partOrderId = partOrderId;
        }
    }

    @HttpPost
    global static void receive() {
        String body = RestContext.request.requestBody?.toString();
        Outcome outcome;
        try {
            outcome = apply(body);
        } catch (JSONException e) {
            outcome = new Outcome(400, 'Invalid JSON: ' + e.getMessage(), null);
        } catch (Exception e) {
            ErrorLogger.log('ErpShipmentResource', 'receive', e, null);
            outcome = new Outcome(500, 'Unexpected error (' + e.getTypeName() + '), logged for support', null);
        }

        String response = JSON.serialize(new Map<String, Object>{ 'result' => outcome.result, 'part_order_id' => outcome.partOrderId });
        RestContext.response.statusCode = outcome.statusCode;
        RestContext.response.addHeader('Content-Type', 'application/json');
        RestContext.response.responseBody = Blob.valueOf(response);

        // System mode: the audit trail must be written even when the caller lacks access.
        insert as system new Integration_Log__c(
            Direction__c = 'Inbound',
            Endpoint__c = 'POST /erp/shipment',
            Request__c = body?.left(32000),
            Response__c = response,
            Status_Code__c = outcome.statusCode,
            Part_Order__c = outcome.partOrderId
        );
    }

    private static Outcome apply(String body) {
        ShipmentEvent event = String.isBlank(body) ? null : (ShipmentEvent) JSON.deserialize(body, ShipmentEvent.class);
        if (event == null || String.isBlank(event.order_ref) || !ACCEPTED.contains(event.status)) {
            return new Outcome(400, 'order_ref and status (Shipped or Delivered) are required', null);
        }

        List<Part_Order__c> found = [
            SELECT Id, Status__c, Tracking_Number__c
            FROM Part_Order__c
            WHERE Order_Ref__c = :event.order_ref
            WITH USER_MODE
            LIMIT 1
        ];
        if (found.isEmpty()) {
            return new Outcome(404, 'Unknown order_ref', null);
        }
        Part_Order__c po = found[0];

        Integer current = PROGRESS.get(po.Status__c) ?? 0;
        Integer incoming = PROGRESS.get(event.status);
        if (incoming < current) {
            return new Outcome(409, 'Stale event: order is already ' + po.Status__c, po.Id);
        }
        if (incoming == current) {
            return new Outcome(200, 'Already applied', po.Id);
        }
        new ShipmentWriter().write(new Part_Order__c(Id = po.Id, Status__c = event.status, Tracking_Number__c = event.tracking_number ?? po.Tracking_Number__c));
        return new Outcome(200, 'Updated to ' + event.status, po.Id);
    }

    /**
     * The only write that ignores sharing. The integration user has View All on Part Order (Modify All would also
     * grant Delete), so it can find any order but has no edit share on it. Only Status and Tracking are written,
     * and only after the lookup above succeeded in user mode.
     */
    private without sharing class ShipmentWriter {
        void write(Part_Order__c change) {
            update as system change;
        }
    }
}
