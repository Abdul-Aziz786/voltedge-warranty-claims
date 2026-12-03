@IsTest
private class TriggerHandlerTest {
    private static List<String> calls = new List<String>();

    private class RecordingHandler extends TriggerHandler {
        public Boolean reenter = false;
        public Boolean fail = false;

        protected override void beforeInsert(List<SObject> r) {
            record('beforeInsert');
            if (reenter) {
                RecordingHandler nested = new RecordingHandler();
                nested.operation = System.TriggerOperation.BEFORE_INSERT;
                nested.run();
            }
            if (fail) {
                throw new DmlException('boom');
            }
        }
        protected override void beforeUpdate(Map<Id, SObject> n, Map<Id, SObject> o) {
            record('beforeUpdate');
        }
        protected override void beforeDelete(Map<Id, SObject> o) {
            record('beforeDelete');
        }
        protected override void afterInsert(Map<Id, SObject> n) {
            record('afterInsert');
        }
        protected override void afterUpdate(Map<Id, SObject> n, Map<Id, SObject> o) {
            record('afterUpdate');
        }
        protected override void afterDelete(Map<Id, SObject> o) {
            record('afterDelete');
        }
        protected override void afterUndelete(Map<Id, SObject> n) {
            record('afterUndelete');
        }
        private void record(String event) {
            calls.add(event);
        }
    }

    private static RecordingHandler handlerFor(System.TriggerOperation op) {
        RecordingHandler h = new RecordingHandler();
        h.operation = op;
        return h;
    }

    private static String handlerName() {
        return String.valueOf(new RecordingHandler()).substringBefore(':');
    }

    @IsTest
    static void run_eachOperation_callsMatchingMethod() {
        Map<System.TriggerOperation, String> expected = new Map<System.TriggerOperation, String>{
            System.TriggerOperation.BEFORE_INSERT => 'beforeInsert',
            System.TriggerOperation.BEFORE_UPDATE => 'beforeUpdate',
            System.TriggerOperation.BEFORE_DELETE => 'beforeDelete',
            System.TriggerOperation.AFTER_INSERT => 'afterInsert',
            System.TriggerOperation.AFTER_UPDATE => 'afterUpdate',
            System.TriggerOperation.AFTER_DELETE => 'afterDelete',
            System.TriggerOperation.AFTER_UNDELETE => 'afterUndelete'
        };
        for (System.TriggerOperation op : expected.keySet()) {
            calls.clear();
            handlerFor(op).run();
            Assert.areEqual(new List<String>{ expected.get(op) }, calls, 'Wrong method for ' + op);
        }
    }

    @IsTest
    static void run_bypassedHandler_skipsUntilCleared() {
        TriggerHandler.bypass(handlerName());
        handlerFor(System.TriggerOperation.BEFORE_INSERT).run();
        Assert.isTrue(calls.isEmpty(), 'Bypassed handler must not run');

        TriggerHandler.clearBypass(handlerName());
        handlerFor(System.TriggerOperation.BEFORE_INSERT).run();
        Assert.areEqual(1, calls.size(), 'Handler must run again after clearBypass');
    }

    @IsTest
    static void run_reentryWhileRunning_isSkipped() {
        RecordingHandler h = handlerFor(System.TriggerOperation.BEFORE_INSERT);
        h.reenter = true;
        h.run();
        Assert.areEqual(1, calls.size(), 'Nested run of the same handler must be skipped');
    }

    @IsTest
    static void run_handlerThrows_guardIsReleased() {
        RecordingHandler h = handlerFor(System.TriggerOperation.BEFORE_INSERT);
        h.fail = true;
        try {
            h.run();
            Assert.fail('Exception expected');
        } catch (DmlException e) {
            Assert.areEqual('boom', e.getMessage(), 'Original exception must propagate');
        }
        handlerFor(System.TriggerOperation.BEFORE_INSERT).run();
        Assert.areEqual(2, calls.size(), 'Handler must run after a previous failure');
    }

    @IsTest
    static void run_userWithBypassPermission_skipsAllHandlers() {
        User loader = TestDataFactory.userWithPermissionSets(new List<String>{ 'VoltEdge_Data_Load' });
        System.runAs(loader) {
            TriggerHandler.userBypass = null; // re-read permission for this user
            handlerFor(System.TriggerOperation.BEFORE_INSERT).run();
        }
        Assert.isTrue(calls.isEmpty(), 'Bypass_Triggers permission must skip handlers');
    }

    @IsTest
    static void run_userWithoutBypassPermission_runsHandlers() {
        User agent = TestDataFactory.userWithPermissionSets(new List<String>{ 'VoltEdge_Support_Agent' });
        System.runAs(agent) {
            TriggerHandler.userBypass = null;
            handlerFor(System.TriggerOperation.BEFORE_INSERT).run();
        }
        Assert.areEqual(1, calls.size(), 'Handlers must run for normal users');
    }
}
