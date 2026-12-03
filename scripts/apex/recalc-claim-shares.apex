// One-off: share already-assigned claims with their center's partner users (claims assigned before the center had
// any partner user, or before ClaimSharingService existed). Safe to re-run: an identical share is not duplicated.
List<Claim__c> claims = [SELECT Id, Service_Center__c FROM Claim__c WHERE Service_Center__c != null];
ClaimSharingService.syncShares(claims, null);
System.debug('Claims checked: ' + claims.size() + ', center shares now: '
    + [SELECT COUNT() FROM Claim__Share WHERE RowCause = 'Service_Center__c']);
