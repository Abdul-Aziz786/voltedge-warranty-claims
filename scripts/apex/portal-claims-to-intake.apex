// One-off: claims raised in the portal before ClaimTriggerHandler gave them to the Claim_Intake queue are owned by the
// customer, and a customer-owned claim can't take the center's share. Move them to the queue, then re-share.
Id intake = [SELECT Id FROM Group WHERE Type = 'Queue' AND DeveloperName = 'Claim_Intake'].Id;
List<Claim__c> claims = [
  SELECT Id, Service_Center__c
  FROM Claim__c
  WHERE OwnerId IN (SELECT Id FROM User WHERE UserType IN ('CspLitePortal', 'PowerCustomerSuccess', 'CustomerSuccess', 'PowerPartner'))
];
for (Claim__c c : claims) {
  c.OwnerId = intake;
}
update claims;
ClaimSharingService.syncShares(claims, null);
System.debug('Moved to Claim Intake: ' + claims.size());
