// Portal step 3 of 3. Creates partner users (one per partner center) and customer users (first two customers).
// No passwords are set: an admin uses "Log in to Experience as User" from the contact. Safe to re-run.
String suffix = '.' + UserInfo.getOrganizationId().left(15).toLowerCase() + '@voltedge.demo';
Map<String, Id> profiles = new Map<String, Id>();
for (Profile p : [SELECT Id, Name FROM Profile WHERE Name IN ('Partner Community User', 'Customer Community User')]) {
    profiles.put(p.Name, p.Id);
}
Map<String, Id> permSets = new Map<String, Id>();
for (PermissionSet ps : [SELECT Id, Name FROM PermissionSet WHERE Name IN ('VoltEdge_Technician', 'VoltEdge_Customer_Portal')]) {
    permSets.put(ps.Name, ps.Id);
}

Map<Id, String> profileByContact = new Map<Id, String>();
Map<Id, Contact> contacts = new Map<Id, Contact>();
for (Contact c : [SELECT Id, FirstName, LastName, Email FROM Contact WHERE LastName = 'Portal Manager' AND Account.IsPartner = TRUE]) {
    contacts.put(c.Id, c);
    profileByContact.put(c.Id, 'Partner Community User');
}
for (Account a : [SELECT PersonContactId, FirstName, LastName, PersonEmail FROM Account WHERE IsPersonAccount = TRUE ORDER BY Name LIMIT 2]) {
    contacts.put(a.PersonContactId, new Contact(Id = a.PersonContactId, FirstName = a.FirstName, LastName = a.LastName, Email = a.PersonEmail));
    profileByContact.put(a.PersonContactId, 'Customer Community User');
}
for (User existing : [SELECT ContactId FROM User WHERE ContactId IN :contacts.keySet()]) {
    contacts.remove(existing.ContactId);
}

List<User> users = new List<User>();
for (Contact c : contacts.values()) {
    String handle = (c.FirstName + '.' + c.LastName).toLowerCase().replaceAll('[^a-z.]', '');
    users.add(new User(ProfileId = profiles.get(profileByContact.get(c.Id)), ContactId = c.Id, FirstName = c.FirstName,
        LastName = c.LastName, Email = c.Email, Username = handle + suffix, Alias = handle.left(8),
        TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'));
}
Database.DMLOptions noEmail = new Database.DMLOptions();
noEmail.EmailHeader.triggerUserEmail = false;
Database.insert(users, noEmail);

List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
for (User u : users) {
    Boolean partner = profileByContact.get(u.ContactId) == 'Partner Community User';
    assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = permSets.get(partner ? 'VoltEdge_Technician' : 'VoltEdge_Customer_Portal')));
}
insert assignments;
System.debug('Portal users created: ' + users.size());
