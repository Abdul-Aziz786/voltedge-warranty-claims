/**
 * Claims list for both portals (customers: their own via the sharing set; partners: their center's via Apex sharing).
 * User mode, so that sharing decides what each user gets. Product and serial come from formula fields, because
 * partners can't read the customer's asset.
 */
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
        Product_Name__c,
        Asset_Serial__c
      FROM Claim__c
      WITH USER_MODE
      ORDER BY CreatedDate DESC
      LIMIT 50
    ];
  }
}
