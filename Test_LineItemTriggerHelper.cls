@isTest
private class Test_LineItemTriggerHelper {

    @testSetup
    static void setupTestData() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            externalId__c = 'EXT-' + String.valueOf(DateTime.now().getTime()),
            bt_stripe__Bill_To__c = acc.Id
        );
        insert doc;

        conference360__Attendee__c attendee = new conference360__Attendee__c(
            conference360__First_Name2__c = 'Test',
            conference360__Last_Name2__c = 'User',
            conference360__Email__c = 'test@example.com',
            conference360__Registration_Status__c = 'Registered'
        );
        insert attendee;
    }

    @isTest
    static void testAfterInsert_LineItemTrigger() {
        bt_stripe__Sales_Document__c doc = [SELECT Id, externalId__c FROM bt_stripe__Sales_Document__c LIMIT 1];
        conference360__Attendee__c attendee = [SELECT Id FROM conference360__Attendee__c LIMIT 1];

        bt_stripe__Line_Item__c li = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            conference360__Attendee__c = attendee.Id,
            bt_stripe__Quantity__c = 1,
            bt_stripe__List_Price__c = 100.0
        );

        Test.startTest();
        insert li;
        Test.stopTest();

        bt_stripe__Line_Item__c inserted = [SELECT Id, bt_stripe__Quantity__c FROM bt_stripe__Line_Item__c WHERE Id = :li.Id];
        System.assertEquals(1, inserted.bt_stripe__Quantity__c);
    }

    @isTest
    static void testAfterUpdate_LineItemTrigger_ChangesDetected() {
        bt_stripe__Sales_Document__c doc = [SELECT Id, externalId__c FROM bt_stripe__Sales_Document__c LIMIT 1];
        conference360__Attendee__c attendee = [SELECT Id FROM conference360__Attendee__c LIMIT 1];

        bt_stripe__Line_Item__c li = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            conference360__Attendee__c = attendee.Id,
            bt_stripe__Quantity__c = 1,
            bt_stripe__List_Price__c = 100.0,
            bt_stripe__Tax_Amount__c = 10.0,
            Line_Item_Status__c = 'Active'
        );
        insert li;

        li.bt_stripe__Quantity__c = 2;
        li.bt_stripe__List_Price__c = 120.0;

        Test.startTest();
        update li;
        Test.stopTest();

        bt_stripe__Line_Item__c updated = [SELECT Id, bt_stripe__Quantity__c, bt_stripe__List_Price__c FROM bt_stripe__Line_Item__c WHERE Id = :li.Id];
        System.assertEquals(2, updated.bt_stripe__Quantity__c);
        System.assertEquals(120.0, updated.bt_stripe__List_Price__c);
    }
}
