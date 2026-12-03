public inherited sharing class AssetTriggerHandler extends TriggerHandler {
    protected override void beforeInsert(List<SObject> newRecords) {
        AssetWarrantyService.apply((List<Asset>) newRecords, null);
    }

    protected override void beforeUpdate(Map<Id, SObject> newRecords, Map<Id, SObject> oldRecords) {
        AssetWarrantyService.apply((List<Asset>) newRecords.values(), (Map<Id, Asset>) oldRecords);
    }
}
