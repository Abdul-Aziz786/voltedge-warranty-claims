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
 * Not covered here: claims assigned before a center had any partner user (no role to share with yet) — they need a
 * recalculation run once the center goes live on the portal.
 */
public without sharing class ClaimSharingService {
  // without sharing: it must find and replace share rows on claims the running user (often a portal customer or the
  // ERP integration user) can't see. It only ever touches rows with its own row cause.
  private static final String ROW_CAUSE = Schema.Claim__Share.RowCause.Service_Center__c;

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

    if (oldClaims != null) {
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
