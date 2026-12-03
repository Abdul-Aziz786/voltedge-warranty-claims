// Portal step 2 of 3. Enables two service centers as partner accounts and adds a "portal" contact to each.
// Safe to re-run. (Only two: the scratch org has 5 Partner Community licenses.)
List<String> centers = new List<String>{ 'Chennai Cool Repairs', 'Delhi Appliance Care' };
List<Account> accounts = [SELECT Id, Name, IsPartner FROM Account WHERE Name IN :centers];
for (Account a : accounts) {
    a.IsPartner = true;
}
update accounts;

Set<Id> haveContact = new Set<Id>();
for (Contact c : [SELECT AccountId FROM Contact WHERE AccountId IN :accounts AND LastName = 'Portal Manager']) {
    haveContact.add(c.AccountId);
}
Id technicianRt = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('Technician').getRecordTypeId();
List<Contact> contacts = new List<Contact>();
for (Account a : accounts) {
    if (!haveContact.contains(a.Id)) {
        contacts.add(new Contact(AccountId = a.Id, FirstName = a.Name.substringBefore(' '), LastName = 'Portal Manager',
            Email = 'partner.' + a.Name.substringBefore(' ').toLowerCase() + '@example.com', RecordTypeId = technicianRt,
            Skills__c = 'AC;Washer;Refrigerator', Active__c = false, Max_Daily_Jobs__c = 0));
    }
}
insert contacts;
System.debug('Partner accounts: ' + accounts.size() + ', new contacts: ' + contacts.size());
