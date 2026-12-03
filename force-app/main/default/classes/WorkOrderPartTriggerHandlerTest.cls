@IsTest
private class WorkOrderPartTriggerHandlerTest {
    @IsTest
    static void insert_noUnitCost_copiesPartPriceAndRollsUp_explicitCostKept() {
        Account customer = TestDataFactory.customer();
        insert customer;
        Product2 p = TestDataFactory.product('Washer');
        insert p;
        Asset a = TestDataFactory.asset(customer.Id, p.Id, Date.today());
        insert a;
        Claim__c c = TestDataFactory.claim(customer.Id, a.Id);
        insert c;
        Work_Order__c wo = new Work_Order__c(Claim__c = c.Id);
        insert wo;
        Part__c motor = TestDataFactory.part(4200);
        Part__c pump = TestDataFactory.part(1100);
        insert new List<Part__c>{ motor, pump };

        insert new List<Work_Order_Part__c>{
            new Work_Order_Part__c(Work_Order__c = wo.Id, Part__c = motor.Id, Quantity__c = 1),
            new Work_Order_Part__c(Work_Order__c = wo.Id, Part__c = pump.Id, Quantity__c = 2, Unit_Cost__c = 1000)
        };

        Assert.areEqual(
            4200,
            [SELECT Unit_Cost__c FROM Work_Order_Part__c WHERE Part__c = :motor.Id].Unit_Cost__c,
            'Part price copied when blank'
        );
        Assert.areEqual(4200 + 2 * 1000, [SELECT Parts_Cost__c FROM Work_Order__c WHERE Id = :wo.Id].Parts_Cost__c, 'Roll-up uses copied and explicit costs');
    }
}
