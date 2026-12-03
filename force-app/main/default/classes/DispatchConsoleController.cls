/**
 * Backend for the dispatch console (Service Managers): pick a center, see its unassigned work orders,
 * assign a technician with the right skill and free capacity, check compatible parts and live ERP stock.
 * Runs in user mode, so the console only shows what the manager may see.
 */
public with sharing class DispatchConsoleController {
  /** Work order statuses that occupy a technician. */
  public static final Set<String> ACTIVE_STATUSES = new Set<String>{
    'Scheduled',
    'In Progress',
    'Waiting for Parts'
  };

  public class TechnicianLoad {
    @AuraEnabled
    public Id id;
    @AuraEnabled
    public String name;
    @AuraEnabled
    public String skills;
    @AuraEnabled
    public Integer openJobs;
    @AuraEnabled
    public Integer maxJobs;
  }

  @AuraEnabled(cacheable=true)
  public static List<Account> getServiceCenters() {
    return [
      SELECT Id, Name, Region__c
      FROM Account
      WHERE
        RecordType.DeveloperName = 'Service_Center'
        AND Active_Partner__c = TRUE
      WITH USER_MODE
      ORDER BY Name
    ];
  }

  @AuraEnabled(cacheable=true)
  public static List<Work_Order__c> getUnassignedWorkOrders(
    Id serviceCenterId
  ) {
    return [
      SELECT
        Id,
        Name,
        Claim__c,
        Claim__r.Name,
        Claim__r.Priority__c,
        Claim__r.SLA_Due__c,
        Claim__r.Escalated__c,
        Claim__r.Fault_Category__c,
        Claim__r.Postal_Code__c,
        Claim__r.Asset__r.Product2.Name,
        Claim__r.Asset__r.Product2.Family
      FROM Work_Order__c
      WHERE
        Status__c = 'Unassigned'
        AND Claim__r.Service_Center__c = :serviceCenterId
      WITH USER_MODE
      ORDER BY Claim__r.SLA_Due__c ASC NULLS LAST
      LIMIT 200
    ];
  }

  @AuraEnabled(cacheable=true)
  public static List<TechnicianLoad> getTechnicians(Id serviceCenterId) {
    Map<Id, Contact> technicians = new Map<Id, Contact>(
      [
        SELECT Id, Name, Skills__c, Max_Daily_Jobs__c
        FROM Contact
        WHERE
          AccountId = :serviceCenterId
          AND RecordType.DeveloperName = 'Technician'
          AND Active__c = TRUE
        WITH USER_MODE
        ORDER BY Name
      ]
    );
    Map<Id, Integer> openJobs = openJobCounts(technicians.keySet());
    List<TechnicianLoad> result = new List<TechnicianLoad>();
    for (Contact t : technicians.values()) {
      TechnicianLoad load = new TechnicianLoad();
      load.id = t.Id;
      load.name = t.Name;
      load.skills = t.Skills__c;
      load.openJobs = openJobs.get(t.Id) ?? 0;
      load.maxJobs = t.Max_Daily_Jobs__c?.intValue() ?? 0;
      result.add(load);
    }
    return result;
  }

  @AuraEnabled
  public static void assignTechnician(
    Id workOrderId,
    Id technicianId,
    Datetime scheduledStart
  ) {
    if (workOrderId == null || technicianId == null) {
      throw error('Choose a work order and a technician.');
    }
    // FOR UPDATE: two dispatchers clicking at once must not both win.
    List<Work_Order__c> found = [
      SELECT
        Id,
        Status__c,
        Claim__r.Service_Center__c,
        Claim__r.Asset__r.Product2.Family
      FROM Work_Order__c
      WHERE Id = :workOrderId
      WITH USER_MODE
      FOR UPDATE
    ];
    if (found.isEmpty()) {
      throw error('Work order not found or not visible to you.');
    }
    Work_Order__c wo = found[0];
    if (wo.Status__c != 'Unassigned') {
      throw error(
        'Someone already dispatched this work order. The list has been refreshed.'
      );
    }

    List<Contact> techs = [
      SELECT Id, Name, AccountId, Active__c, Skills__c, Max_Daily_Jobs__c
      FROM Contact
      WHERE Id = :technicianId
      WITH USER_MODE
    ];
    if (techs.isEmpty() || !techs[0].Active__c) {
      throw error('Technician is not active.');
    }
    Contact tech = techs[0];
    if (tech.AccountId != wo.Claim__r.Service_Center__c) {
      throw error(
        tech.Name + ' does not work at this claim\'s service center.'
      );
    }
    String family = wo.Claim__r.Asset__r?.Product2?.Family;
    List<String> skills = String.isBlank(tech.Skills__c)
      ? new List<String>()
      : tech.Skills__c.split(';');
    if (family != null && !skills.contains(family)) {
      throw error(tech.Name + ' is not skilled for ' + family + '.');
    }
    Integer open = openJobCounts(new Set<Id>{ tech.Id }).get(tech.Id) ?? 0;
    if (open >= (tech.Max_Daily_Jobs__c ?? 0)) {
      throw error(tech.Name + ' is fully booked (' + open + ' open jobs).');
    }

    // Fresh record: user-mode DML rejects the queried master-detail (Claim__c), which is not updateable.
    Work_Order__c change = new Work_Order__c(
      Id = wo.Id,
      Technician__c = tech.Id,
      Scheduled_Start__c = scheduledStart ?? Datetime.now(),
      Status__c = 'Scheduled'
    );
    try {
      update as user change;
    } catch (DmlException e) {
      ErrorLogger.log(
        'DispatchConsoleController',
        'assignTechnician',
        e,
        workOrderId
      );
      throw error(e.getDmlMessage(0));
    }
  }

  @AuraEnabled(cacheable=true)
  public static List<Part__c> getCompatibleParts(String family) {
    if (String.isBlank(family)) {
      return new List<Part__c>();
    }
    return [
      SELECT Id, Name, ERP_Part_Code__c, Unit_Cost__c
      FROM Part__c
      WHERE Compatible_Family__c INCLUDES (:family)
      WITH USER_MODE
      ORDER BY Name
    ];
  }

  /** Not cacheable: stock is live and every check is logged. */
  @AuraEnabled
  public static List<ErpClient.StockLevel> getPartStock(String partCode) {
    if (String.isBlank(partCode)) {
      throw error('Part code is required.');
    }
    ErpClient client = new ErpClient();
    try {
      return client.getStock(partCode);
    } catch (ErpClient.ErpException e) {
      throw error('ERP stock check failed: ' + e.getMessage());
    } finally {
      // System mode: managers read logs but the audit trail must not depend on their create access.
      insert as system client.takeLogs();
    }
  }

  // System mode: a technician's load includes work orders the manager cannot see (other managers' claims).
  private static Map<Id, Integer> openJobCounts(Set<Id> technicianIds) {
    Map<Id, Integer> counts = new Map<Id, Integer>();
    for (AggregateResult r : [
      SELECT Technician__c tech, COUNT(Id) total
      FROM Work_Order__c
      WHERE Technician__c IN :technicianIds AND Status__c IN :ACTIVE_STATUSES
      WITH SYSTEM_MODE
      GROUP BY Technician__c
    ]) {
      counts.put((Id) r.get('tech'), (Integer) r.get('total'));
    }
    return counts;
  }

  private static AuraHandledException error(String message) {
    AuraHandledException e = new AuraHandledException(message);
    e.setMessage(message);
    return e;
  }
}
