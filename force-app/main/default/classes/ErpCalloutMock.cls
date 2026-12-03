/** Configurable fake ERP for tests: fixed status/body, or a timeout. Records every request it receives. */
@IsTest
public class ErpCalloutMock implements HttpCalloutMock {
    public Integer statusCode = 200;
    public String body = '{}';
    public Boolean timeout = false;
    public List<HttpRequest> requests = new List<HttpRequest>();

    public static ErpCalloutMock respond(Integer statusCode, String body) {
        ErpCalloutMock m = new ErpCalloutMock();
        m.statusCode = statusCode;
        m.body = body;
        return m;
    }

    public static String orderBody(String status) {
        return '{"order_ref":"x","status":"' + status + '","warehouse":"CHN","available":3,"replayed":false}';
    }

    public HttpResponse respond(HttpRequest req) {
        requests.add(req);
        if (timeout) {
            throw new CalloutException('Read timed out');
        }
        HttpResponse res = new HttpResponse();
        res.setStatusCode(statusCode);
        res.setHeader('Content-Type', 'application/json');
        res.setBody(body);
        return res;
    }
}
