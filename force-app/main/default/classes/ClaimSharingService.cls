/**
 * Apex managed sharing for Claim__c, row cause Service_Center__c ("Assigned Service Center").
 * The partner users of the claim's service center get Edit on the claim (Edit, not Read: Work_Order__c is
 * master-detail with writeRequiresMasterRead = false, so editing a work order needs Edit on its claim).
 * When the claim moves to another center, or loses its center, the old center's access goes away.
 *
 * Who: one share per claim, to the RoleAndSubordinates group of the center's top partner role. Every partner user of
 * the center sits in that role or below it, so users added later get access with no extra code. This relies on
 * Account Role Optimization being off (SharingSettings): with it on, a center's first partner user gets a per-user
 * role that is not linked to the account.
 *
 * Contract: ClaimSharingServiceTest. Called from ClaimTriggerHandler after insert and after update.
 * Portal users: a share can't be inserted in a portal user's transaction (raising a claim, accepting a paid repair quote),
 * even as system (INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY). Those publish Claim_Share_Request__e instead, and
 * ClaimShareRequestTrigger shares the claims to their current center as the Automated Process user after commit. A claim
 * owned by a high-volume portal user can't take the share at all, whoever inserts it, so ClaimTriggerHandler gives
 * portal-raised claims to the Claim_Intake queue.
 *
 * Repair: recalculate() puts every claim's center share back to what it should be. ClaimShareRecalcBatch runs it nightly,
 * which covers claims assigned before their center had any partner user (no role to share with yet), share requests
 * that failed to publish, and shares removed by hand.
 */
public without sharing class ClaimSharingService {
  // without sharing: it must find and replace share rows on claims the running user (often a portal customer or the
  // ERP integration user) can't see. It only ever touches rows with its own row cause.
  private static final String ROW_CAUSE = Schema.Claim__Share.RowCause.Service_Center__c;
  // Anyone else (portal users) hands off to Claim_Share_Request__e. Automated Process runs the event trigger itself.
  private static final Set<String> INTERNAL_USER_TYPES = new Set<String>{
    'Standard',
    'AutomatedProcess'
  };

  public class SharingException extends Exception {
  }

  public static void syncShares(
    List<Claim__c> claims,
    Map<Id, Claim__c> oldClaims
  ) {
    Map<Id, Id> newCenterByClaim = new Map<Id, Id>(); // value may be null: the claim lost its center
    for (Claim__c c : claims) {
      Id oldCenter = oldClaims?.get(c.Id)?.Service_Center__c;
      if (c.Service_Center__c != oldCenter) {
        newCenterByClaim.put(c.Id, c.Service_Center__c);
      }
    }
    if (newCenterByClaim.isEmpty()) {
      return;
    }
    if (!INTERNAL_USER_TYPES.contains(UserInfo.getUserType())) {
      requestShares(newCenterByClaim.keySet());
      return;
    }
    replaceShares(newCenterByClaim, oldClaims != null);
  }

  /** ClaimShareRequestTrigger: share the requested claims to the center they have now. */
  public static void handleRequests(List<Claim_Share_Request__e> requests) {
    Set<Id> claimIds = new Set<Id>();
    for (Claim_Share_Request__e r : requests) {
      for (String claimId : r.Claim_Ids__c.split(',')) {
        claimIds.add(Id.valueOf(claimId));
      }
    }
    Map<Id, Id> centerByClaim = new Map<Id, Id>();
    for (Claim__c c : [
      SELECT Id, Service_Center__c
      FROM Claim__c
      WHERE Id IN :claimIds
      WITH SYSTEM_MODE
    ]) {
      centerByClaim.put(c.Id, c.Service_Center__c);
    }
    try {
      replaceShares(centerByClaim, true);
    } catch (Exception e) {
      ErrorLogger.log('ClaimSharingService', 'handleRequests', e, null);
      throw e; // also shows in the event subscriber's errors
    }
  }

  /**
   * Makes each claim's center shares match its current center: adds the missing share, removes shares to any other
   * group (or all of them when the claim has no center). Claims that are already right are not touched.
   * Partial success: a claim that can't take a share (e.g. still owned by a high-volume portal user) is logged once
   * with the rest of the run's failures and doesn't block the others.
   */
  public static void recalculate(List<Claim__c> claims) {
    Set<Id> centers = new Set<Id>();
    for (Claim__c c : claims) {
      centers.add(c.Service_Center__c);
    }
    centers.remove(null);
    Map<Id, Id> groupByCenter = partnerGroups(centers);

    Map<Id, Id> expectedGroupByClaim = new Map<Id, Id>(); // value null: no share expected
    for (Claim__c c : claims) {
      expectedGroupByClaim.put(c.Id, groupByCenter.get(c.Service_Center__c));
    }
    Set<Id> alreadyShared = new Set<Id>();
    List<Claim__Share> wrong = new List<Claim__Share>();
    for (Claim__Share s : [
      SELECT Id, ParentId, UserOrGroupId
      FROM Claim__Share
      WHERE ParentId IN :expectedGroupByClaim.keySet() AND RowCause = :ROW_CAUSE
      WITH SYSTEM_MODE
    ]) {
      if (s.UserOrGroupId == expectedGroupByClaim.get(s.ParentId)) {
        alreadyShared.add(s.ParentId);
      } else {
        wrong.add(s);
      }
    }
    List<Claim__Share> missing = new List<Claim__Share>();
    for (Id claimId : expectedGroupByClaim.keySet()) {
      Id groupId = expectedGroupByClaim.get(claimId);
      if (groupId != null && !alreadyShared.contains(claimId)) {
        missing.add(
          new Claim__Share(
            ParentId = claimId,
            UserOrGroupId = groupId,
            AccessLevel = 'Edit',
            RowCause = ROW_CAUSE
          )
        );
      }
    }
    delete as system wrong;
    if (!missing.isEmpty()) {
      ErrorLogger.log(
        'ClaimSharingService',
        'recalculate',
        Database.insert(missing, false, AccessLevel.SYSTEM_MODE),
        missing
      );
    }
  }

  private static void requestShares(Set<Id> claimIds) {
    Database.SaveResult published = EventBus.publish(
      new Claim_Share_Request__e(
        Claim_Ids__c = String.join(new List<Id>(claimIds), ',')
      )
    );
    if (!published.isSuccess()) {
      // Don't fail the customer's save: logged, and the nightly ClaimShareRecalcBatch repairs it.
      ErrorLogger.log(
        'ClaimSharingService',
        'requestShares',
        new SharingException(
          'Claim_Share_Request__e not published: ' + published.getErrors()
        ),
        null
      );
    }
  }

  /** Replaces this row cause's shares on the given claims; value null = the claim has no center now. */
  private static void replaceShares(
    Map<Id, Id> newCenterByClaim,
    Boolean deleteOld
  ) {
    if (deleteOld) {
      delete as system [
        SELECT Id
        FROM Claim__Share
        WHERE ParentId IN :newCenterByClaim.keySet() AND RowCause = :ROW_CAUSE
        WITH SYSTEM_MODE
      ];
    }

    Set<Id> centers = new Set<Id>(newCenterByClaim.values());
    centers.remove(null); // a null in "PortalAccountId IN :centers" would match every internal role
    Map<Id, Id> groupByCenter = partnerGroups(centers);

    List<Claim__Share> shares = new List<Claim__Share>();
    for (Id claimId : newCenterByClaim.keySet()) {
      Id groupId = groupByCenter.get(newCenterByClaim.get(claimId));
      if (groupId != null) {
        shares.add(
          new Claim__Share(
            ParentId = claimId,
            UserOrGroupId = groupId,
            AccessLevel = 'Edit',
            RowCause = ROW_CAUSE
          )
        );
      }
    }
    insert as system shares;
  }

  /** Center Id -> RoleAndSubordinates group of its top partner role. Centers without partner users are absent. */
  private static Map<Id, Id> partnerGroups(Set<Id> centers) {
    Map<Id, Id> result = new Map<Id, Id>();
    if (centers.isEmpty()) {
      return result;
    }
    // A center's top partner role is the one whose parent is not another role of the same center.
    Map<Id, UserRole> roles = new Map<Id, UserRole>(
      [
        SELECT Id, ParentRoleId, PortalAccountId
        FROM UserRole
        WHERE PortalAccountId IN :centers
        WITH SYSTEM_MODE
      ]
    );
    Map<Id, Id> centerByTopRole = new Map<Id, Id>();
    for (UserRole r : roles.values()) {
      UserRole parent = roles.get(r.ParentRoleId);
      if (parent == null || parent.PortalAccountId != r.PortalAccountId) {
        centerByTopRole.put(r.Id, r.PortalAccountId);
      }
    }
    for (Group g : [
      SELECT Id, RelatedId
      FROM Group
      WHERE
        Type = 'RoleAndSubordinates'
        AND RelatedId IN :centerByTopRole.keySet()
      WITH SYSTEM_MODE
    ]) {
      result.put(centerByTopRole.get(g.RelatedId), g.Id);
    }
    return result;
  }
}
