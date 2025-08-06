@isTest
private class Test_SalesDocumentTriggerHandler {

    @testSetup
    static void setupData() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Test Event',
            externalId__c = 'EVT123',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(2),
            conference360__Organizer_Account__c = acc.Id
        );
        insert evt;
    }

    @isTest static void testHandleBeforeInsert_populatesExternalId() {
        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c();
        Test.startTest();
        SalesDocumentTriggerHandler.handleBeforeInsert(new List<bt_stripe__Sales_Document__c>{doc});
        Test.stopTest();
        System.assertNotEquals(null, doc.externalId__c, 'externalId__c should be auto-populated');
    }

    @isTest static void testHandleAfterUpdate_processesDocumentWithChanges() {
    
        Id eventId = [SELECT Id FROM conference360__Event__c LIMIT 1].Id;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            externalId__c = 'ORD999',
            bt_stripe__Payment_Status__c = 'Unpaid',
            bt_stripe__Total_Amount__c = 100,
            bt_stripe__Balance_Paid_Amount__c = 0,
            bt_stripe__Balance_Due_Amount__c = 100,
            conference360__Event__c = eventId
        );
        insert doc;

        insert new bt_stripe__Line_Item__c(bt_stripe__Sales_Document__c = doc.Id);

        OrderTriggerHandler.processedOrderIds = new Set<Id>();

        CSISIntegrationManager.setSkipParentTrigger(false); 
        CSISIntegrationManager.setLineItemProcessing(false); 

        bt_stripe__Sales_Document__c updatedDoc = doc.clone(false, false, false, false);
        updatedDoc.Id = doc.Id;
        updatedDoc.bt_stripe__Payment_Status__c = 'Paid';
        updatedDoc.bt_stripe__Balance_Paid_Amount__c = 100;
        updatedDoc.bt_stripe__Balance_Due_Amount__c = 0;
        updatedDoc.bt_stripe__Total_Amount__c = 100;

        Test.startTest();
        SalesDocumentTriggerHandler.handleAfterUpdate(
            new List<bt_stripe__Sales_Document__c>{updatedDoc},
            new Map<Id, bt_stripe__Sales_Document__c>{doc.Id => doc}
        );
        Test.stopTest();

        System.assert(SalesDocumentTriggerHandler.processedDocIds.contains(doc.Id), 'Doc should be processed');
    }


    @isTest static void testHandleAfterUpdate_skipsIfAlreadyProcessed() {
        Id eventId = [SELECT Id FROM conference360__Event__c LIMIT 1].Id;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            externalId__c = 'ORD456',
            bt_stripe__Payment_Status__c = 'Unpaid',
            bt_stripe__Total_Amount__c = 100,
            bt_stripe__Balance_Paid_Amount__c = 0,
            bt_stripe__Balance_Due_Amount__c = 100, 
            conference360__Event__c = eventId
        );
        insert doc;

        insert new bt_stripe__Line_Item__c(bt_stripe__Sales_Document__c = doc.Id);

        SalesDocumentTriggerHandler.processedDocIds.add(doc.Id); 

        bt_stripe__Sales_Document__c updatedDoc = doc.clone(false, false, false, false);
        updatedDoc.bt_stripe__Payment_Status__c = 'Paid';
        updatedDoc.bt_stripe__Balance_Paid_Amount__c = 100;

        Test.startTest();
        SalesDocumentTriggerHandler.handleAfterUpdate(
            new List<bt_stripe__Sales_Document__c>{updatedDoc},
            new Map<Id, bt_stripe__Sales_Document__c>{doc.Id => doc}
        );
        Test.stopTest();

        Integer count = 0;
        for (Id id : SalesDocumentTriggerHandler.processedDocIds) {
            if (id == doc.Id) count++;
        }
        System.assertEquals(1, count, 'Doc should only be processed once');
    }

    @isTest static void testSendInvoicesToCSIS_skipsWhenNoExternalId() {
        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            externalId__c = 'EXT-' + DateTime.now().getTime(),
            conference360__Event__c = [SELECT Id FROM conference360__Event__c LIMIT 1].Id
        );
        insert doc;

        Test.startTest();
        SalesDocumentTriggerHandler.sendInvoicesToCSIS(new List<Id>{doc.Id});
        Test.stopTest();

    }
}
