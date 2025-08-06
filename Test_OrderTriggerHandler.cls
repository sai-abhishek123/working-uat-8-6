@isTest
private class Test_OrderTriggerHandler {

    @testSetup
    static void setupData() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'Test Event', Approved_to_Send_to_CSIS__c = true);
        insert evt;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            externalId__c = 'EXT-' + DateTime.now().getTime(),
            bt_stripe__Bill_To__c = acc.Id,
            bt_stripe__Total_Amount__c = 500.00,
            bt_stripe__Payment_Status__c = 'Unpaid',
            bt_stripe__Balance_Paid_Amount__c = 0.00,
            conference360__Event__c = evt.Id
        );
        insert doc;

        bt_stripe__Line_Item__c li = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            bt_stripe__Quantity__c = 1,
            bt_stripe__List_Price__c = 500.00
        );
        insert li;
    }

    @isTest
    static void testHandleAfterUpdate_WithRelevantChanges() {
        bt_stripe__Sales_Document__c original = [
            SELECT Id, bt_stripe__Total_Amount__c, bt_stripe__Balance_Paid_Amount__c, 
                   bt_stripe__Payment_Status__c, bt_stripe__Bill_To__c, conference360__Event__c 
            FROM bt_stripe__Sales_Document__c
            LIMIT 1
        ];

        bt_stripe__Sales_Document__c updated = original.clone(false);
        updated.Id = original.Id;
        updated.bt_stripe__Total_Amount__c = 999.99;
        updated.bt_stripe__Balance_Paid_Amount__c = 500.00;
        updated.bt_stripe__Payment_Status__c = 'Paid';

        Map<Id, bt_stripe__Sales_Document__c> oldMap = new Map<Id, bt_stripe__Sales_Document__c>{ original.Id => original };

        Test.startTest();
        OrderTriggerHandler.handleAfterUpdate(new List<bt_stripe__Sales_Document__c>{ updated }, oldMap);
        Test.stopTest();
    }

    @isTest
    static void testHandleAfterUpdate_NoRelevantChanges() {
        bt_stripe__Sales_Document__c original = [
            SELECT Id, bt_stripe__Total_Amount__c, bt_stripe__Balance_Paid_Amount__c, 
                   bt_stripe__Payment_Status__c, bt_stripe__Bill_To__c, conference360__Event__c 
            FROM bt_stripe__Sales_Document__c
            LIMIT 1
        ];

        bt_stripe__Sales_Document__c updated = original.clone(false);
        updated.Id = original.Id;

        Map<Id, bt_stripe__Sales_Document__c> oldMap = new Map<Id, bt_stripe__Sales_Document__c>{ original.Id => original };

        Test.startTest();
        OrderTriggerHandler.handleAfterUpdate(new List<bt_stripe__Sales_Document__c>{ updated }, oldMap);
        Test.stopTest();
    }
}
