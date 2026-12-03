/**
 * Sets SLA_Due__c when a claim is approved: now + SLA_Setting__mdt hours for its priority.
 * Calendar hours, not business hours (shortcut: switch to BusinessHours.add() if the business
 * defines working hours). An existing due date is never moved, so reassignment does not reset the
 * promise made to the customer.
 */
public inherited sharing class ClaimSlaService {
    private static final String DEFAULT_PRIORITY = 'Medium';

    public static void setDueDates(List<Claim__c> claims) {
        Map<String, SLA_Setting__mdt> byPriority = new Map<String, SLA_Setting__mdt>();
        for (SLA_Setting__mdt s : SLA_Setting__mdt.getAll().values()) {
            byPriority.put(s.Priority__c, s);
        }
        Datetime now = Datetime.now();
        for (Claim__c c : claims) {
            SLA_Setting__mdt setting = byPriority.get(c.Priority__c ?? DEFAULT_PRIORITY);
            if (c.SLA_Due__c == null && setting?.Resolution_Hours__c != null) {
                c.SLA_Due__c = now.addMinutes((setting.Resolution_Hours__c * 60).intValue());
            }
        }
    }
}
