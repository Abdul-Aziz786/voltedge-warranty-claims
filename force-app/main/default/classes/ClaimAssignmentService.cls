/**
 * Assigns approved claims to a service center (before insert/update, no DML):
 *  - candidates: active Service Center accounts whose Service_Area__c covers the claim's postal code
 *  - capacity:   open claims (Assigned / In Repair) must stay below Max_Open_Work_Orders__c
 *  - choice:     lowest load ratio (open / capacity); tie -> larger capacity
 * Claims with no candidate stay Approved and unassigned, for a dispatcher to handle.
 * Load is counted once per call and incremented in memory, so a 200-claim insert spreads correctly.
 */
public inherited sharing class ClaimAssignmentService {
    public static final Set<String> OPEN_STATUSES = new Set<String>{ 'Assigned', 'In Repair' };

    public static void assign(List<Claim__c> claims) {
        List<Claim__c> toAssign = new List<Claim__c>();
        Set<String> postalCodes = new Set<String>();
        for (Claim__c c : claims) {
            if (c.Service_Center__c == null && String.isNotBlank(c.Postal_Code__c)) {
                toAssign.add(c);
                postalCodes.add(c.Postal_Code__c);
            }
        }
        if (toAssign.isEmpty()) {
            return;
        }

        // System mode: routing must see every center and every open claim, not just the user's.
        Map<String, List<Id>> centersByPostal = new Map<String, List<Id>>();
        Map<Id, Decimal> capacity = new Map<Id, Decimal>();
        for (Service_Area__c area : [
            SELECT Postal_Code__c, Service_Center__c, Service_Center__r.Max_Open_Work_Orders__c
            FROM Service_Area__c
            WHERE
                Postal_Code__c IN :postalCodes
                AND Service_Center__r.Active_Partner__c = TRUE
                AND Service_Center__r.RecordType.DeveloperName = 'Service_Center'
            WITH SYSTEM_MODE
        ]) {
            if (!centersByPostal.containsKey(area.Postal_Code__c)) {
                centersByPostal.put(area.Postal_Code__c, new List<Id>());
            }
            centersByPostal.get(area.Postal_Code__c).add(area.Service_Center__c);
            capacity.put(area.Service_Center__c, area.Service_Center__r.Max_Open_Work_Orders__c ?? 0);
        }
        Map<Id, Integer> load = openClaimCounts(capacity.keySet());

        for (Claim__c c : toAssign) {
            Id center = pick(centersByPostal.get(c.Postal_Code__c), capacity, load);
            if (center != null) {
                c.Service_Center__c = center;
                c.Status__c = 'Assigned';
                load.put(center, load.get(center) + 1);
            }
        }
    }

    private static Id pick(List<Id> candidates, Map<Id, Decimal> capacity, Map<Id, Integer> load) {
        Id best;
        Decimal bestRatio;
        for (Id center : candidates ?? new List<Id>()) {
            Decimal cap = capacity.get(center);
            Integer open = load.get(center);
            if (open >= cap) {
                continue;
            }
            Decimal ratio = open / cap;
            if (best == null || ratio < bestRatio || (ratio == bestRatio && cap > capacity.get(best))) {
                best = center;
                bestRatio = ratio;
            }
        }
        return best;
    }

    private static Map<Id, Integer> openClaimCounts(Set<Id> centerIds) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (Id center : centerIds) {
            counts.put(center, 0);
        }
        for (AggregateResult r : [
            SELECT Service_Center__c center, COUNT(Id) total
            FROM Claim__c
            WHERE Service_Center__c IN :centerIds AND Status__c IN :OPEN_STATUSES
            WITH SYSTEM_MODE
            GROUP BY Service_Center__c
        ]) {
            counts.put((Id) r.get('center'), (Integer) r.get('total'));
        }
        return counts;
    }
}
