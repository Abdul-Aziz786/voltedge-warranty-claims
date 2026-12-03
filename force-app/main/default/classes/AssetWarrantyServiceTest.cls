@IsTest
private class AssetWarrantyServiceTest {
    private static Integer acMonths() {
        return WarrantyRules.byFamily().get('AC').Warranty_Months__c.intValue();
    }

    private static Asset newAsset(Product2 p, Date purchased) {
        Account customer = TestDataFactory.customer();
        insert customer;
        Asset a = TestDataFactory.asset(customer.Id, p.Id, purchased);
        a.Serial_Key__c = null; // let the trigger fill it
        return a;
    }

    @IsTest
    static void insert_withPurchaseDate_setsWarrantyEndAndSerialKey() {
        Product2 ac = TestDataFactory.product('AC');
        insert ac;
        Date purchased = Date.today().addMonths(-2);
        Asset a = newAsset(ac, purchased);
        insert a;

        a = [SELECT SerialNumber, Serial_Key__c, Warranty_End_Date__c FROM Asset WHERE Id = :a.Id];
        Assert.areEqual(purchased.addMonths(acMonths()), a.Warranty_End_Date__c, 'End date = purchase + rule months');
        Assert.areEqual(a.SerialNumber, a.Serial_Key__c, 'Serial key mirrors serial number');
    }

    @IsTest
    static void insert_withExplicitEndDate_keepsIt() {
        Product2 ac = TestDataFactory.product('AC');
        insert ac;
        Asset a = newAsset(ac, Date.today());
        Date extended = Date.today().addYears(5);
        a.Warranty_End_Date__c = extended;
        insert a;
        Assert.areEqual(extended, [SELECT Warranty_End_Date__c FROM Asset WHERE Id = :a.Id].Warranty_End_Date__c, 'Extended warranty kept');
    }

    @IsTest
    static void update_purchaseDateChanged_recalculates_otherEdit_keepsManualDate() {
        Product2 ac = TestDataFactory.product('AC');
        insert ac;
        Asset a = newAsset(ac, Date.today().addMonths(-2));
        insert a;

        Date newPurchase = Date.today().addMonths(-5);
        a.PurchaseDate = newPurchase;
        update a;
        Assert.areEqual(newPurchase.addMonths(acMonths()), [SELECT Warranty_End_Date__c FROM Asset WHERE Id = :a.Id].Warranty_End_Date__c, 'Recalculated');

        Date manual = Date.today().addYears(3);
        a.Warranty_End_Date__c = manual;
        update a;
        a.Dealer_Name__c = 'Croma';
        update a;
        Assert.areEqual(manual, [SELECT Warranty_End_Date__c FROM Asset WHERE Id = :a.Id].Warranty_End_Date__c, 'Manual extension survives unrelated edits');
    }

    @IsTest
    static void insert_productWithoutRule_leavesEndDateBlank() {
        Product2 p = TestDataFactory.product('AC');
        p.Family = null;
        insert p;
        Asset a = newAsset(p, Date.today());
        insert a;
        Assert.isNull([SELECT Warranty_End_Date__c FROM Asset WHERE Id = :a.Id].Warranty_End_Date__c, 'No rule -> no end date');
    }

    @IsTest
    static void insert_bulk200_allCalculated() {
        Product2 ac = TestDataFactory.product('AC');
        insert ac;
        Account customer = TestDataFactory.customer();
        insert customer;
        List<Asset> assets = new List<Asset>();
        for (Integer i = 0; i < 200; i++) {
            Asset a = TestDataFactory.asset(customer.Id, ac.Id, Date.today());
            a.Serial_Key__c = null;
            assets.add(a);
        }
        Test.startTest();
        insert assets;
        Test.stopTest();
        Assert.areEqual(200, [SELECT COUNT() FROM Asset WHERE Warranty_End_Date__c != NULL AND Serial_Key__c != NULL], 'All 200 processed');
    }
}
