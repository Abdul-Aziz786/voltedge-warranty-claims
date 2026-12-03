/**
 * Base class for every trigger handler: one trigger per object, the trigger only calls
 * `new XTriggerHandler().run();` and the handler overrides the events it needs.
 *
 * Built in:
 *  - Dispatch on Trigger.operationType to the matching virtual method.
 *  - Re-entry guard: while a handler is running, DML it causes on the same object does not
 *    re-run that handler (stops update -> trigger -> update loops).
 *  - Bypass per handler in code (`TriggerHandler.bypass('ClaimTriggerHandler')`) or for all
 *    handlers via the `Bypass_Triggers` custom permission (data loads, migrations).
 */
public virtual inherited sharing class TriggerHandler {
    @TestVisible
    private static final Set<String> BYPASSED = new Set<String>();
    @TestVisible
    private static final Set<String> RUNNING = new Set<String>();
    @TestVisible
    private static Boolean userBypass;

    @TestVisible
    protected System.TriggerOperation operation;
    @TestVisible
    protected List<SObject> newList;
    @TestVisible
    protected List<SObject> oldList;
    @TestVisible
    protected Map<Id, SObject> newMap;
    @TestVisible
    protected Map<Id, SObject> oldMap;

    public TriggerHandler() {
        if (Trigger.isExecuting) {
            operation = Trigger.operationType;
            newList = Trigger.new;
            oldList = Trigger.old;
            newMap = Trigger.newMap;
            oldMap = Trigger.oldMap;
        }
    }

    public void run() {
        String name = handlerName();
        if (isBypassed(name) || RUNNING.contains(name)) {
            return;
        }
        RUNNING.add(name);
        try {
            dispatch();
        } finally {
            RUNNING.remove(name);
        }
    }

    private void dispatch() {
        switch on operation {
            when BEFORE_INSERT {
                beforeInsert(newList);
            }
            when BEFORE_UPDATE {
                beforeUpdate(newMap, oldMap);
            }
            when BEFORE_DELETE {
                beforeDelete(oldMap);
            }
            when AFTER_INSERT {
                afterInsert(newMap);
            }
            when AFTER_UPDATE {
                afterUpdate(newMap, oldMap);
            }
            when AFTER_DELETE {
                afterDelete(oldMap);
            }
            when AFTER_UNDELETE {
                afterUndelete(newMap);
            }
        }
    }

    // ---- Bypass API
    public static void bypass(String handlerName) {
        BYPASSED.add(handlerName);
    }

    public static void clearBypass(String handlerName) {
        BYPASSED.remove(handlerName);
    }

    public static Boolean isBypassed(String handlerName) {
        if (userBypass == null) {
            userBypass = FeatureManagement.checkPermission('Bypass_Triggers');
        }
        return userBypass || BYPASSED.contains(handlerName);
    }

    // `String.valueOf(this)` is "ClassName:[fields...]"; no reflection API gives the class name directly.
    private String handlerName() {
        return String.valueOf(this).substringBefore(':');
    }

    // ---- Events to override
    protected virtual void beforeInsert(List<SObject> newRecords) {
    }
    protected virtual void beforeUpdate(Map<Id, SObject> newRecords, Map<Id, SObject> oldRecords) {
    }
    protected virtual void beforeDelete(Map<Id, SObject> oldRecords) {
    }
    protected virtual void afterInsert(Map<Id, SObject> newRecords) {
    }
    protected virtual void afterUpdate(Map<Id, SObject> newRecords, Map<Id, SObject> oldRecords) {
    }
    protected virtual void afterDelete(Map<Id, SObject> oldRecords) {
    }
    protected virtual void afterUndelete(Map<Id, SObject> newRecords) {
    }
}
