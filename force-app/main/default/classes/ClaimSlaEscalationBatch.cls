/**
 * Hourly: flags unresolved claims past SLA_Due__c as Escalated__c and sends the "Claim SLA Breach"
 * custom notification to the claim owner and the Service Escalations group, plus one digest email per escalation inbox
 * (SLA_Setting__mdt.Escalation_Email__c of the claim's priority).
 * Schedule once per org: ClaimSlaEscalationBatch.scheduleHourly();
 */
public inherited sharing class ClaimSlaEscalationBatch implements Database.Batchable<SObject>, Schedulable {
  public static final String JOB_NAME = 'Claim SLA Escalation (hourly)';
  private static final Set<String> FINISHED = new Set<String>{
    'Resolved',
    'Closed',
    'Rejected'
  };

  /** Digests sent by this transaction; the tests read them. */
  @TestVisible
  private static List<Messaging.SingleEmailMessage> sentDigests = new List<Messaging.SingleEmailMessage>();

  public static Id scheduleHourly() {
    return System.schedule(
      JOB_NAME,
      '0 0 * * * ?',
      new ClaimSlaEscalationBatch()
    );
  }

  public void execute(SchedulableContext ctx) {
    Database.executeBatch(this, 200);
  }

  public Database.QueryLocator start(Database.BatchableContext ctx) {
    Datetime now = Datetime.now();
    return Database.getQueryLocator(
      [
        SELECT
          Id,
          Name,
          OwnerId,
          Priority__c,
          SLA_Due__c,
          Service_Center__r.Name
        FROM Claim__c
        WHERE
          SLA_Due__c < :now
          AND Escalated__c = FALSE
          AND Status__c NOT IN :FINISHED
        WITH SYSTEM_MODE
      ]
    );
  }

  public void execute(Database.BatchableContext ctx, List<Claim__c> scope) {
    for (Claim__c c : scope) {
      c.Escalated__c = true;
    }
    List<Database.SaveResult> results = Database.update(
      scope,
      false,
      AccessLevel.SYSTEM_MODE
    );
    ErrorLogger.log('ClaimSlaEscalationBatch', 'execute', results, scope);

    List<Claim__c> escalated = new List<Claim__c>();
    for (Integer i = 0; i < results.size(); i++) {
      if (results[i].isSuccess()) {
        escalated.add(scope[i]);
      }
    }
    notify(escalated);
    emailEscalationInboxes(escalated);
  }

  @SuppressWarnings('PMD.EmptyStatementBlock')
  public void finish(Database.BatchableContext ctx) {
    // Nothing to do; failures are already in Error_Log__c.
  }

  private static void notify(List<Claim__c> claims) {
    List<CustomNotificationType> types = [
      SELECT Id
      FROM CustomNotificationType
      WHERE DeveloperName = 'Claim_SLA_Breach'
      WITH SYSTEM_MODE
    ];
    if (claims.isEmpty() || types.isEmpty()) {
      return;
    }
    List<Group> escalationGroup = [
      SELECT Id
      FROM Group
      WHERE DeveloperName = 'Service_Escalations'
      WITH SYSTEM_MODE
    ];
    for (Claim__c c : claims) {
      Set<String> recipients = new Set<String>{ c.OwnerId };
      if (!escalationGroup.isEmpty()) {
        recipients.add(escalationGroup[0].Id);
      }
      Messaging.CustomNotification n = new Messaging.CustomNotification();
      n.setNotificationTypeId(types[0].Id);
      n.setTargetId(c.Id);
      n.setTitle('SLA breached: ' + c.Name);
      n.setBody(
        (c.Priority__c ?? 'Medium') +
          ' priority claim was due ' +
          c.SLA_Due__c.format() +
          '. Service center: ' +
          (c.Service_Center__r?.Name ?? 'unassigned') +
          '.'
      );
      try {
        n.send(recipients);
      } catch (Exception e) {
        // The escalation flag is already saved; a failed notification must not undo it.
        ErrorLogger.log('ClaimSlaEscalationBatch', 'notify', e, c.Id);
      }
    }
  }

  private static void emailEscalationInboxes(List<Claim__c> claims) {
    Map<String, String> inboxByPriority = new Map<String, String>();
    for (SLA_Setting__mdt s : SLA_Setting__mdt.getAll().values()) {
      if (String.isNotBlank(s.Escalation_Email__c)) {
        inboxByPriority.put(s.Priority__c, s.Escalation_Email__c);
      }
    }
    Map<String, List<String>> linesByInbox = new Map<String, List<String>>();
    for (Claim__c c : claims) {
      String inbox = inboxByPriority.get(c.Priority__c ?? 'Medium');
      if (inbox == null) {
        continue;
      }
      if (!linesByInbox.containsKey(inbox)) {
        linesByInbox.put(inbox, new List<String>());
      }
      linesByInbox.get(inbox)
        .add(
          '- ' +
            c.Name +
            ' (' +
            (c.Priority__c ?? 'Medium') +
            '), due ' +
            c.SLA_Due__c.format() +
            ', center: ' +
            (c.Service_Center__r?.Name ?? 'unassigned')
        );
    }
    List<Messaging.SingleEmailMessage> digests = new List<Messaging.SingleEmailMessage>();
    for (String inbox : linesByInbox.keySet()) {
      List<String> lines = linesByInbox.get(inbox);
      Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
      m.setToAddresses(new List<String>{ inbox });
      m.setSubject(lines.size() + ' warranty claim(s) breached SLA');
      m.setPlainTextBody(
        'These claims passed their SLA without being resolved:\n\n' +
        String.join(lines, '\n')
      );
      m.setSaveAsActivity(false);
      digests.add(m);
    }
    if (digests.isEmpty()) {
      return;
    }
    sentDigests.addAll(digests);
    try {
      Messaging.sendEmail(digests, false);
    } catch (Exception e) {
      // Like the notification: the escalation flag is saved either way.
      ErrorLogger.log(
        'ClaimSlaEscalationBatch',
        'emailEscalationInboxes',
        e,
        null
      );
    }
  }
}
