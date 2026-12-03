/** Warranty_Rule__mdt keyed by product family. getAll() is cached by the platform and uses no SOQL. */
public inherited sharing class WarrantyRules {
    public static Map<String, Warranty_Rule__mdt> byFamily() {
        Map<String, Warranty_Rule__mdt> rules = new Map<String, Warranty_Rule__mdt>();
        for (Warranty_Rule__mdt r : Warranty_Rule__mdt.getAll().values()) {
            rules.put(r.Product_Family__c, r);
        }
        return rules;
    }

    public static Set<String> excludedFaults(Warranty_Rule__mdt rule) {
        Set<String> faults = new Set<String>();
        for (String f : (rule.Excluded_Faults__c ?? '').split(';')) {
            if (String.isNotBlank(f)) {
                faults.add(f.trim());
            }
        }
        return faults;
    }
}
