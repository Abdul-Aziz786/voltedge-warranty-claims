/**
 * Warranty eligibility engine. Runs before insert of Claim__c and decides, without any DML:
 *
 *   1. Invalid Serial   asset has no serial, or belongs to a different customer   -> Rejected
 *   2. (no rule)        no Warranty_Rule__mdt for the product family              -> Needs Review
 *   3. Duplicate        open claim on the same asset inside the rule's window     -> Rejected
 *   4. (no dates)       warranty end cannot be determined                         -> Needs Review
 *   5. Out of Warranty  warranty ended before today                               -> Rejected (Paid Repair)
 *   6. Excluded Fault   fault listed in the rule's Excluded_Faults__c             -> Rejected
 *   7. (fault Other)    fault cannot be assessed automatically                    -> Needs Review
 *   otherwise                                                                     -> Auto-Approved
 *
 * Order matters: a fraudulent or duplicate claim is reported as such even if it is also expired.
 * Rules live in Warranty_Rule__mdt so the business changes terms without a deployment.
 */
public inherited sharing class ClaimEligibilityService {
    public static final String AUTO_APPROVED = 'Auto-Approved';
    public static final String NEEDS_REVIEW = 'Needs Review';
    public static final String REJECTED = 'Rejected';

    private class Decision {
        public String result;
        public String reason;
        Decision(String result, String reason) {
            this.result = result;
            this.reason = reason;
        }
    }

    public static void evaluate(List<Claim__c> claims) {
        Set<Id> assetIds = new Set<Id>();
        for (Claim__c c : claims) {
            assetIds.add(c.Asset__c);
        }
        Map<String, Warranty_Rule__mdt> rules = WarrantyRules.byFamily();

        // System mode on purpose: the decision must be the same whoever submits the claim. A portal
        // customer cannot see other claims on the asset, but they still count as duplicates.
        Map<Id, Asset> assets = new Map<Id, Asset>(
            [SELECT Id, AccountId, Serial_Key__c, PurchaseDate, Warranty_End_Date__c, Product2.Family FROM Asset WHERE Id IN :assetIds WITH SYSTEM_MODE]
        );
        Map<Id, List<Datetime>> recentClaims = recentClaimDates(assetIds, maxWindowDays(rules));

        Date today = Date.today();
        for (Claim__c c : claims) {
            Asset a = assets.get(c.Asset__c);
            Warranty_Rule__mdt rule = rules.get(a?.Product2?.Family);
            Decision d = decide(c, a, rule, recentClaims.get(c.Asset__c), today);
            apply(c, d);
            if (d.result != REJECTED) {
                // A second claim for the same asset in this same insert is a duplicate of this one.
                if (!recentClaims.containsKey(c.Asset__c)) {
                    recentClaims.put(c.Asset__c, new List<Datetime>());
                }
                recentClaims.get(c.Asset__c).add(Datetime.now());
            }
        }
    }

    private static Decision decide(Claim__c c, Asset a, Warranty_Rule__mdt rule, List<Datetime> priorClaims, Date today) {
        if (a == null || String.isBlank(a.Serial_Key__c) || a.AccountId != c.Customer__c) {
            return new Decision(REJECTED, 'Invalid Serial');
        }
        if (rule == null) {
            return new Decision(NEEDS_REVIEW, null);
        }
        if (isDuplicate(priorClaims, rule)) {
            return new Decision(REJECTED, 'Duplicate');
        }
        Date warrantyEnd = a.Warranty_End_Date__c ?? a.PurchaseDate?.addMonths(rule.Warranty_Months__c.intValue());
        if (warrantyEnd == null) {
            return new Decision(NEEDS_REVIEW, null);
        }
        if (warrantyEnd < today) {
            return new Decision(REJECTED, 'Out of Warranty');
        }
        if (WarrantyRules.excludedFaults(rule).contains(c.Fault_Category__c)) {
            return new Decision(REJECTED, 'Excluded Fault');
        }
        if (String.isBlank(c.Fault_Category__c) || c.Fault_Category__c == 'Other') {
            return new Decision(NEEDS_REVIEW, null);
        }
        return new Decision(AUTO_APPROVED, null);
    }

    private static Boolean isDuplicate(List<Datetime> priorClaims, Warranty_Rule__mdt rule) {
        if (priorClaims == null) {
            return false;
        }
        Datetime windowStart = Datetime.now().addDays(-(rule.Duplicate_Window_Days__c ?? 0).intValue());
        for (Datetime created : priorClaims) {
            if (created >= windowStart) {
                return true;
            }
        }
        return false;
    }

    private static void apply(Claim__c c, Decision d) {
        c.Eligibility_Result__c = d.result;
        c.Rejection_Reason__c = d.reason;
        c.Status__c = d.result == AUTO_APPROVED ? 'Approved' : d.result;
        if (d.reason == 'Out of Warranty') {
            c.Claim_Type__c = 'Paid Repair';
        } else if (d.result != REJECTED) {
            c.Claim_Type__c = 'In Warranty';
        }
    }

    /** Created dates of non-rejected claims per asset, within the widest window of any rule. */
    private static Map<Id, List<Datetime>> recentClaimDates(Set<Id> assetIds, Integer windowDays) {
        Map<Id, List<Datetime>> byAsset = new Map<Id, List<Datetime>>();
        Datetime since = Datetime.now().addDays(-windowDays);
        for (Claim__c c : [
            SELECT Asset__c, CreatedDate
            FROM Claim__c
            WHERE Asset__c IN :assetIds AND CreatedDate >= :since AND Status__c != 'Rejected'
            WITH SYSTEM_MODE
        ]) {
            if (!byAsset.containsKey(c.Asset__c)) {
                byAsset.put(c.Asset__c, new List<Datetime>());
            }
            byAsset.get(c.Asset__c).add(c.CreatedDate);
        }
        return byAsset;
    }

    private static Integer maxWindowDays(Map<String, Warranty_Rule__mdt> rules) {
        Integer maxDays = 0;
        for (Warranty_Rule__mdt r : rules.values()) {
            maxDays = Math.max(maxDays, r.Duplicate_Window_Days__c?.intValue() ?? 0);
        }
        return maxDays;
    }
}
