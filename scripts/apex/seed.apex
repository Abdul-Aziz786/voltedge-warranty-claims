// Seed reference + demo data for a fresh scratch org.
// Run: sf apex run -f scripts/apex/seed.apex -o voltedge
// Safe to re-run: exits if seed data already exists.
if (![SELECT Id FROM Product2 WHERE Model_Code__c = 'VE-WM-7KG' LIMIT 1].isEmpty()) {
    System.debug('Seed data already present, nothing to do.');
    return;
}

Id scRt = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Service_Center').getRecordTypeId();
Id paRt = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
Id techRt = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('Technician').getRecordTypeId();

// --- Product models
List<Product2> products = new List<Product2>{
    new Product2(Name = 'VoltEdge Front Load Washer 7kg', Family = 'Washer', Model_Code__c = 'VE-WM-7KG', IsActive = true),
    new Product2(Name = 'VoltEdge Inverter AC 1.5T', Family = 'AC', Model_Code__c = 'VE-AC-15T', IsActive = true),
    new Product2(Name = 'VoltEdge Double Door Fridge 340L', Family = 'Refrigerator', Model_Code__c = 'VE-RF-340', IsActive = true)
};
insert products;

// --- Service centers, technicians, service areas
List<Account> centers = new List<Account>{
    new Account(Name = 'Chennai Cool Repairs', RecordTypeId = scRt, Region__c = 'South', Max_Open_Work_Orders__c = 20, Open_Work_Orders__c = 0, Active_Partner__c = true),
    new Account(Name = 'Delhi Appliance Care', RecordTypeId = scRt, Region__c = 'North', Max_Open_Work_Orders__c = 15, Open_Work_Orders__c = 0, Active_Partner__c = true),
    new Account(Name = 'Mumbai Service Hub', RecordTypeId = scRt, Region__c = 'West', Max_Open_Work_Orders__c = 25, Open_Work_Orders__c = 0, Active_Partner__c = true),
    new Account(Name = 'Chennai Express Service', RecordTypeId = scRt, Region__c = 'South', Max_Open_Work_Orders__c = 5, Open_Work_Orders__c = 0, Active_Partner__c = true)
};
insert centers;

List<Contact> techs = new List<Contact>();
List<String> techNames = new List<String>{ 'Ravi Kumar', 'Arun Prakash', 'Vikram Singh', 'Sameer Khan', 'Rohit Patil', 'Imran Shaikh', 'Karthik Raja' };
List<String> techSkills = new List<String>{ 'Washer;AC', 'Refrigerator', 'AC;Refrigerator', 'Washer', 'Washer;AC;Refrigerator', 'AC', 'Washer;Refrigerator' };
List<Integer> techCenter = new List<Integer>{ 0, 0, 1, 1, 2, 2, 3 };
for (Integer i = 0; i < techNames.size(); i++) {
    techs.add(new Contact(
        FirstName = techNames[i].substringBefore(' '), LastName = techNames[i].substringAfter(' '),
        RecordTypeId = techRt, AccountId = centers[techCenter[i]].Id,
        Skills__c = techSkills[i], Active__c = true, Max_Daily_Jobs__c = 4
    ));
}
insert techs;

List<Service_Area__c> areas = new List<Service_Area__c>();
for (String pin : new List<String>{ '600001', '600017', '600040' }) {
    areas.add(new Service_Area__c(Service_Center__c = centers[0].Id, Postal_Code__c = pin));
}
areas.add(new Service_Area__c(Service_Center__c = centers[3].Id, Postal_Code__c = '600017')); // overlap: assignment must pick by capacity
for (String pin : new List<String>{ '110001', '110016' }) {
    areas.add(new Service_Area__c(Service_Center__c = centers[1].Id, Postal_Code__c = pin));
}
for (String pin : new List<String>{ '400001', '400050' }) {
    areas.add(new Service_Area__c(Service_Center__c = centers[2].Id, Postal_Code__c = pin));
}
insert areas;

// --- Spare parts (mirrors ERP catalog)
insert new List<Part__c>{
    new Part__c(Name = 'Drum Motor', ERP_Part_Code__c = 'P-WM-MOTOR', Unit_Cost__c = 4200, Compatible_Family__c = 'Washer'),
    new Part__c(Name = 'Drain Pump', ERP_Part_Code__c = 'P-WM-PUMP', Unit_Cost__c = 1100, Compatible_Family__c = 'Washer'),
    new Part__c(Name = 'Door Gasket', ERP_Part_Code__c = 'P-WM-GASKET', Unit_Cost__c = 650, Compatible_Family__c = 'Washer'),
    new Part__c(Name = 'Inverter Compressor', ERP_Part_Code__c = 'P-AC-COMP', Unit_Cost__c = 9800, Compatible_Family__c = 'AC'),
    new Part__c(Name = 'PCB Control Board', ERP_Part_Code__c = 'P-AC-PCB', Unit_Cost__c = 3500, Compatible_Family__c = 'AC;Refrigerator'),
    new Part__c(Name = 'Fan Motor', ERP_Part_Code__c = 'P-AC-FAN', Unit_Cost__c = 1800, Compatible_Family__c = 'AC'),
    new Part__c(Name = 'Thermostat', ERP_Part_Code__c = 'P-RF-THERMO', Unit_Cost__c = 900, Compatible_Family__c = 'Refrigerator'),
    new Part__c(Name = 'Gas Refill Kit', ERP_Part_Code__c = 'P-RF-GAS', Unit_Cost__c = 1500, Compatible_Family__c = 'AC;Refrigerator')
};

// --- Customers (Person Accounts)
List<String> custNames = new List<String>{
    'Priya Raman', 'Arjun Mehta', 'Fatima Begum', 'Suresh Iyer', 'Neha Sharma',
    'Rahul Verma', 'Anita Desai', 'Mohammed Rizwan', 'Lakshmi Narayan', 'Deepak Joshi'
};
List<Account> customers = new List<Account>();
for (String n : custNames) {
    customers.add(new Account(
        FirstName = n.substringBefore(' '), LastName = n.substringAfter(' '), RecordTypeId = paRt,
        PersonEmail = n.replace(' ', '.').toLowerCase() + '@example.com'
    ));
}
insert customers;

// --- Registered products: mix of in-warranty, expired, and one defective batch (B-2026-07)
Map<String, Integer> warrantyMonths = new Map<String, Integer>();
for (Warranty_Rule__mdt r : Warranty_Rule__mdt.getAll().values()) {
    warrantyMonths.put(r.Product_Family__c, r.Warranty_Months__c.intValue());
}
List<Integer> ageMonths = new List<Integer>{ 2, 5, 8, 11, 14, 20, 26, 3, 6, 1, 9, 30, 4, 7, 13 };
List<Asset> assets = new List<Asset>();
for (Integer i = 0; i < ageMonths.size(); i++) {
    Product2 p = products[Math.mod(i, products.size())];
    Date purchased = Date.today().addMonths(-ageMonths[i]);
    String serial = 'SN' + p.Model_Code__c.right(3) + String.valueOf(10000 + i);
    assets.add(new Asset(
        Name = p.Name, Product2Id = p.Id, AccountId = customers[Math.mod(i, customers.size())].Id,
        SerialNumber = serial, Serial_Key__c = serial, PurchaseDate = purchased,
        Warranty_End_Date__c = purchased.addMonths(warrantyMonths.get(p.Family)),
        Manufacturing_Batch__c = (p.Family == 'AC' && i < 9) ? 'B-2026-07' : 'B-2026-0' + String.valueOf(Math.mod(i, 5) + 1),
        Dealer_Name__c = new List<String>{ 'Vasanth & Co', 'Croma', 'Reliance Digital' }[Math.mod(i, 3)]
    ));
}
insert assets;

System.debug(
    'Seeded: ' + products.size() + ' products, ' + centers.size() + ' centers, ' + techs.size() + ' technicians, ' +
    areas.size() + ' service areas, 8 parts, ' + customers.size() + ' customers, ' + assets.size() + ' assets.'
);
