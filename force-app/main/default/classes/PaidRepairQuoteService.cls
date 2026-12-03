/**
 * A portal customer's answer to a paid repair quote; called by the screen flow Accept_Paid_Repair_Quote.
 * Accept: the claim becomes a Paid Repair and is Approved, so the claim trigger routes it to a center and opens a work
 * order like any approved claim. Decline: the claim stays Rejected.
 */
public without sharing class PaidRepairQuoteService {
  // without sharing: customers only have Read on their claims (sharing set). The write is guarded instead: the claim
  // must belong to the running user's account and still have an open quote.
  public class QuoteException extends Exception {
  }

  public class Response {
    @InvocableVariable(required=true label='Claim Id')
    public Id claimId;
    @InvocableVariable(required=true label='Accepted')
    public Boolean accepted;
  }

  @InvocableMethod(label='Respond to Paid Repair Quote' category='VoltEdge')
  public static void respond(List<Response> responses) {
    Map<Id, Boolean> acceptedByClaim = new Map<Id, Boolean>();
    for (Response r : responses) {
      acceptedByClaim.put(r.claimId, r.accepted);
    }
    Id accountId = [
      SELECT AccountId
      FROM User
      WHERE Id = :UserInfo.getUserId()
      WITH SYSTEM_MODE
    ]
    .AccountId;
    if (accountId == null) {
      throw new QuoteException(Label.CP_Quote_Unavailable);
    }
    List<Claim__c> claims = [
      SELECT Id
      FROM Claim__c
      WHERE
        Id IN :acceptedByClaim.keySet()
        AND Customer__c = :accountId
        AND Status__c = 'Rejected'
        AND Quote_Status__c = 'Offered'
      WITH SYSTEM_MODE
    ];
    // Same message for "not yours" and "already answered": don't reveal other customers' claims.
    if (claims.size() != acceptedByClaim.size()) {
      throw new QuoteException(Label.CP_Quote_Unavailable);
    }
    for (Claim__c c : claims) {
      if (acceptedByClaim.get(c.Id)) {
        c.Quote_Status__c = 'Accepted';
        c.Claim_Type__c = 'Paid Repair';
        c.Status__c = 'Approved';
      } else {
        c.Quote_Status__c = 'Declined';
      }
    }
    update as system claims;
  }
}
