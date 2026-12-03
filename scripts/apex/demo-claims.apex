// Demo data for the dispatch console: one claim per in-warranty seed asset, spread over the
// Chennai, Delhi and Mumbai service areas. The claim trigger approves, routes and creates the
// work orders, so this only inserts claims. Safe to re-run: assets that already have a claim are skipped.
//   sf apex run -o voltedge -f scripts/apex/demo-claims.apex
List<String> pins = new List<String>{ '600001', '600040', '110001', '400001' };
List<String> faults = new List<String>{ 'Not Cooling', 'Leakage', 'Electrical', 'Noise' };
List<String> priorities = new List<String>{ 'High', 'Medium', 'Low' };

Set<Id> claimed = new Set<Id>();
for (Claim__c c : [SELECT Asset__c FROM Claim__c]) {
    claimed.add(c.Asset__c);
}
List<Claim__c> claims = new List<Claim__c>();
Integer i = 0;
for (Asset a : [
    SELECT Id, AccountId FROM Asset
    WHERE Warranty_End_Date__c >= TODAY AND AccountId != null AND Id NOT IN :claimed
    ORDER BY SerialNumber
    LIMIT 8
]) {
    claims.add(new Claim__c(
        Customer__c = a.AccountId,
        Asset__c = a.Id,
        Fault_Category__c = faults[Math.mod(i, faults.size())],
        Priority__c = priorities[Math.mod(i, priorities.size())],
        Postal_Code__c = pins[Math.mod(i, pins.size())],
        Description__c = 'Demo claim for the dispatch console',
        Status__c = 'New'
    ));
    i++;
}
insert claims;
System.debug('Demo claims inserted: ' + claims.size() + ', work orders now: ' + [SELECT COUNT() FROM Work_Order__c]);
