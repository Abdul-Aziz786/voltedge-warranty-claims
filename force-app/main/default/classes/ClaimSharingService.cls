/**
 * Apex managed sharing for Claim__c, row cause Service_Center__c ("Assigned Service Center").
 * The partner users of the claim's service center get Edit on the claim (Edit, not Read: Work_Order__c is
 * master-detail with writeRequiresMasterRead = false, so editing a work order needs Edit on its claim).
 * When the claim moves to another center, or loses its center, the old center's access goes away.
 *
 * OWNER-WRITTEN (CLAUDE.md). The contract is ClaimSharingServiceTest. Called from ClaimTriggerHandler
 * after insert and after update.
 *
 * Suggested steps (bulk, no SOQL/DML in loops):
 *  1. Collect claims whose Service_Center__c is new (insert) or changed (update). Nothing else needs work.
 *  2. Delete existing Claim__Share rows for those claims WHERE RowCause = Schema.Claim__Share.RowCause.Service_Center__c.
 *     (Only your row cause: never touch Owner or Manual shares.)
 *  3. Find who to share with. Partner users of an account sit in portal roles: UserRole.PortalAccountId = center.
 *     Each role has a public Group (Group.RelatedId = role Id, Type 'Role' or 'RoleAndSubordinates').
 *     Sharing to a group, not to each user, means new partner users get access with no extra code.
 *     Decide: which role(s) / group type covers every partner user of the center?
 *  4. Insert one Claim__Share per claim and group: ParentId, UserOrGroupId, AccessLevel 'Edit', RowCause as above.
 *     Centers with no partner users have no portal roles yet: skip them, no error.
 *  5. Decide the sharing keyword (with / without / inherited) and write the one-line reason, per apex-standards.
 *
 * Interview angles: why Apex sharing survives owner changes (Manual shares are deleted), why a row cause is only on
 * custom objects, and what happens to claims assigned before a center had partner users (recalculation batch).
 */
public inherited sharing class ClaimSharingService {
  public static void syncShares(
    List<Claim__c> claims,
    Map<Id, Claim__c> oldClaims
  ) {
    // TODO(owner): implement the steps above. ClaimSharingServiceTest fails until then.
    return;
  }
}
