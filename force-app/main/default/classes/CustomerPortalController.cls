/** Customer portal reads. User mode: the Customer_Own_Records sharing set limits results to the customer's own claims. */
public with sharing class CustomerPortalController {
  @AuraEnabled(cacheable=true)
  public static List<Claim__c> getMyClaims() {
    return [
      SELECT
        Id,
        Name,
        Status__c,
        Fault_Category__c,
        CreatedDate,
        Asset__r.Product2.Name
      FROM Claim__c
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 50
    ];
  }
}
