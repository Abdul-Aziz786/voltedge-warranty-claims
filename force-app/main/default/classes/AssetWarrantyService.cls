/**
 * Keeps Asset warranty data consistent (before insert / before update):
 *  - Serial_Key__c mirrors SerialNumber, because the standard field cannot be marked unique.
 *  - Warranty_End_Date__c = PurchaseDate + Warranty_Rule__mdt months for the product family.
 *    On insert it is only filled when blank (an extended warranty may be sold at purchase);
 *    on update it is recalculated only when PurchaseDate or Product2Id changes, so manual
 *    extensions survive unrelated edits.
 */
public inherited sharing class AssetWarrantyService {
    public static void apply(List<Asset> assets, Map<Id, Asset> oldAssets) {
        List<Asset> needsWarranty = new List<Asset>();
        Set<Id> productIds = new Set<Id>();

        for (Asset a : assets) {
            Asset old = oldAssets?.get(a.Id);
            if (String.isNotBlank(a.SerialNumber) && (old == null || a.SerialNumber != old.SerialNumber)) {
                a.Serial_Key__c = a.SerialNumber;
            }
            Boolean recalc = old == null
                ? a.Warranty_End_Date__c == null
                : (a.PurchaseDate != old.PurchaseDate || a.Product2Id != old.Product2Id);
            if (recalc) {
                needsWarranty.add(a);
                productIds.add(a.Product2Id);
            }
        }
        if (needsWarranty.isEmpty()) {
            return;
        }

        // System mode: warranty terms must not depend on whether the user can see the product record.
        Map<Id, Product2> products = new Map<Id, Product2>([SELECT Id, Family FROM Product2 WHERE Id IN :productIds WITH SYSTEM_MODE]);
        Map<String, Warranty_Rule__mdt> rules = WarrantyRules.byFamily();

        for (Asset a : needsWarranty) {
            Warranty_Rule__mdt rule = rules.get(products.get(a.Product2Id)?.Family);
            a.Warranty_End_Date__c = (a.PurchaseDate == null || rule == null)
                ? null
                : a.PurchaseDate.addMonths(rule.Warranty_Months__c.intValue());
        }
    }
}
