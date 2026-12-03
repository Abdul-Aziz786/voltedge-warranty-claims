/**
 * Tells people about claim changes; called by ClaimTriggerHandler after insert and after update.
 *  - Customer emails (templates in "VoltEdge Customer Emails"): Claim_Assigned when the claim gets or changes its
 *    service center, Claim_Rejected when it is rejected, Paid_Repair_Quote when an agent offers a quote.
 *  - "Claim Assigned" custom notification to the partner users of the new center.
 * All emails of a transaction go in one Messaging.sendEmail call (the limit is 10 calls per transaction), with partial
 * success. Nothing here may fail the claim save: failures are logged with ErrorLogger.
 */
public inherited sharing class ClaimNotificationService {
  public class NotificationException extends Exception {
  }

  /** What was sent in this transaction; the tests read them. */
  @TestVisible
  private static List<Messaging.SingleEmailMessage> sentEmails = new List<Messaging.SingleEmailMessage>();
  @TestVisible
  private static Map<Id, Set<String>> notifiedByClaim = new Map<Id, Set<String>>();

  public static void notify(
    List<Claim__c> claims,
    Map<Id, Claim__c> oldClaims
  ) {
    Map<Id, String> templateByClaim = new Map<Id, String>();
    List<Claim__c> assigned = new List<Claim__c>();
    for (Claim__c c : claims) {
      Claim__c old = oldClaims?.get(c.Id);
      if (
        c.Service_Center__c != null &&
        c.Service_Center__c != old?.Service_Center__c
      ) {
        templateByClaim.put(c.Id, 'Claim_Assigned');
        assigned.add(c);
      } else if (c.Status__c == 'Rejected' && old?.Status__c != 'Rejected') {
        templateByClaim.put(c.Id, 'Claim_Rejected');
      }
      if (c.Quote_Status__c == 'Offered' && old?.Quote_Status__c != 'Offered') {
        templateByClaim.put(c.Id, 'Paid_Repair_Quote');
      }
    }
    if (!templateByClaim.isEmpty()) {
      emailCustomers(templateByClaim);
    }
    if (!assigned.isEmpty()) {
      notifyCenters(assigned);
    }
  }

  private static void emailCustomers(Map<Id, String> templateByClaim) {
    Map<String, Id> templateIds = new Map<String, Id>();
    for (EmailTemplate t : [
      SELECT Id, DeveloperName
      FROM EmailTemplate
      WHERE DeveloperName IN :new Set<String>(templateByClaim.values())
      WITH SYSTEM_MODE
    ]) {
      templateIds.put(t.DeveloperName, t.Id);
    }
    List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
    List<Id> emailClaimIds = new List<Id>();
    for (Claim__c c : [
      SELECT Id, Customer__r.PersonContactId, Customer__r.PersonEmail
      FROM Claim__c
      WHERE Id IN :templateByClaim.keySet()
      WITH SYSTEM_MODE
    ]) {
      Id templateId = templateIds.get(templateByClaim.get(c.Id));
      if (
        templateId == null ||
        c.Customer__r?.PersonContactId == null ||
        String.isBlank(c.Customer__r.PersonEmail)
      ) {
        continue; // no template deployed, or a customer we can't email
      }
      Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
      m.setTemplateId(templateId);
      m.setTargetObjectId(c.Customer__r.PersonContactId);
      m.setWhatId(c.Id);
      m.setSaveAsActivity(false);
      emails.add(m);
      emailClaimIds.add(c.Id);
    }
    if (emails.isEmpty()) {
      return;
    }
    sentEmails.addAll(emails);
    try {
      // Fails fast, before any send, when the batch would pass the org's daily single-email limit.
      Messaging.reserveSingleEmailCapacity(emails.size());
      List<Messaging.SendEmailResult> results = Messaging.sendEmail(
        emails,
        false
      );
      List<String> failures = new List<String>();
      for (Integer i = 0; i < results.size(); i++) {
        if (!results[i].isSuccess()) {
          failures.add(
            emailClaimIds[i] + ': ' + results[i].getErrors()[0].getMessage()
          );
        }
      }
      logOnce('emailCustomers', failures);
    } catch (Exception e) {
      // e.g. the daily email limit: the claim change itself must still save
      ErrorLogger.log('ClaimNotificationService', 'emailCustomers', e, null);
    }
  }

  /** One log entry per transaction, not one per message: each entry is a Publish Immediately event (limit 150). */
  private static void logOnce(String method, List<String> failures) {
    if (failures.isEmpty()) {
      return;
    }
    List<String> sample = new List<String>();
    for (Integer i = 0; i < Math.min(5, failures.size()); i++) {
      sample.add(failures[i]);
    }
    ErrorLogger.log(
      'ClaimNotificationService',
      method,
      new NotificationException(
        failures.size() + ' failed, e.g. ' + String.join(sample, '; ')
      ),
      null
    );
  }

  private static void notifyCenters(List<Claim__c> claims) {
    List<CustomNotificationType> types = [
      SELECT Id
      FROM CustomNotificationType
      WHERE DeveloperName = 'Claim_Assigned'
      WITH SYSTEM_MODE
    ];
    if (types.isEmpty()) {
      return;
    }
    Set<Id> centers = new Set<Id>();
    for (Claim__c c : claims) {
      centers.add(c.Service_Center__c);
    }
    Map<Id, Set<String>> usersByCenter = new Map<Id, Set<String>>();
    for (User u : [
      SELECT Id, Contact.AccountId
      FROM User
      WHERE
        IsActive = TRUE
        AND UserType = 'PowerPartner'
        AND Contact.AccountId IN :centers
      WITH SYSTEM_MODE
    ]) {
      if (!usersByCenter.containsKey(u.Contact.AccountId)) {
        usersByCenter.put(u.Contact.AccountId, new Set<String>());
      }
      usersByCenter.get(u.Contact.AccountId).add(u.Id);
    }
    List<String> failures = new List<String>();
    for (Claim__c c : claims) {
      Set<String> recipients = usersByCenter.get(c.Service_Center__c);
      if (recipients == null) {
        continue; // center not on the portal yet
      }
      Messaging.CustomNotification n = new Messaging.CustomNotification();
      n.setNotificationTypeId(types[0].Id);
      n.setTargetId(c.Id);
      n.setTitle('New claim assigned: ' + c.Name);
      n.setBody(
        (c.Priority__c ?? 'Medium') +
          ' priority, ' +
          (c.Fault_Category__c ?? 'fault not given') +
          (c.SLA_Due__c == null ? '.' : '. Due ' + c.SLA_Due__c.format() + '.')
      );
      notifiedByClaim.put(c.Id, recipients);
      try {
        n.send(recipients);
      } catch (Exception e) {
        failures.add(c.Id + ': ' + e.getMessage());
      }
    }
    logOnce('notifyCenters', failures);
  }
}
