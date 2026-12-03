// Portal step 1 of 3. A partner or customer account's owner must have a role; seed accounts are owned by the admin.
// Partner roles are created beneath the owner's role, so service operations sees partner work.
User me = [SELECT Id, UserRoleId FROM User WHERE Id = :UserInfo.getUserId()];
if (me.UserRoleId == null) {
    me.UserRoleId = [SELECT Id FROM UserRole WHERE DeveloperName = 'VE_Service_Operations_Director'].Id;
    update me;
}
System.debug('Admin role set');
