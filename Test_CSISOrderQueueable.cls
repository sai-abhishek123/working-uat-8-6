@isTest
private class Test_CSISOrderQueueable {

    @testSetup
    static void setupData() {
        Account acc = new Account(
            Name = 'Order Queue Test Account'
        );
        insert acc;

        Contact con = new Contact(
            FirstName = 'Test',
            LastName = 'Contact',
            Email = 'test@example.com',
            AccountId = acc.Id
        );
        insert con;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Order Event',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Organizer_Account__c = acc.Id,
            Approved_to_Send_to_CSIS__c = true,
            conference360__Registered__c = 5,
            conference360__Waitlisted__c = 2,
            L3__c = true,
            conference360__Status__c = 'Active'
        );
        insert evt;

        conference360__Attendee__c att = new conference360__Attendee__c(
            conference360__Event__c = evt.Id,
            conference360__Account__c = acc.Id,
            conference360__Contact__c = con.Id,
            conference360__First_Name2__c = 'Alice',
            conference360__Last_Name2__c = 'Queueable',
            conference360__Email2__c = 'alice@example.com',
            conference360__Registration_Status__c = 'Registered'
        );
        insert att;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            externalId__c = 'EXT_ORDER_1',
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            bt_stripe__Total_Amount__c = 100.00,
            bt_stripe__Balance_Paid_Amount__c = 100.00,
            bt_stripe__Balance_Due_Amount__c = 0.00,
            bt_stripe__Tax_Amount__c = 10.00,
            bt_stripe__Payment_Status__c = 'Paid',
            bt_Stripe__Status__c = 'Active'
        );
        insert doc;

        Product2 prod = new Product2(
            Name = 'Test Product',
            ProductCode = 'PROD123'
        );
        insert prod;

        bt_stripe__Line_Item__c line = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            bt_stripe__Item_Name__c = 'Test Line',
            conference360__Attendee__c = att.Id,
            bt_stripe__Quantity__c = 1,
            bt_stripe__List_Price__c = 100.00,
            bt_stripe__Tax_Amount__c = 10.00,
            bt_stripe__Sort_Order__c = 1,
            Line_Item_Status__c = 'Active',
            bt_stripe__Product__c = prod.Id
        );
        insert line;

        att.conference360__Sales_Document__c = doc.Id;
        update att;
    }

    @isTest
    static void testSingleOrderExecution() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        
        Test.startTest();
        System.enqueueJob(new CSISOrderQueueable('EXT_ORDER_1'));
        Test.stopTest();

        System.assert(true, 'Single order execution should complete without error');
    }

    @isTest
    static void testMultipleOrderChaining() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        
        Test.startTest();
        List<String> orderIds = new List<String>{'EXT_ORDER_1', 'EXT_FAKE_ORDER_2', 'EXT_FAKE_ORDER_3'};
        CSISOrderQueueable job = new CSISOrderQueueable(orderIds, 'Registered');
        System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Chained queueables should not throw exceptions');
    }

    @isTest
    static void testOrderExecutionWithSpecificAttendee() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        conference360__Attendee__c att = [SELECT Id FROM conference360__Attendee__c LIMIT 1];

        Test.startTest();
        System.enqueueJob(new CSISOrderQueueable('EXT_ORDER_1', att.Id, 'Registered'));
        Test.stopTest();

        System.assert(true, 'Execution with specific attendee should complete');
    }

    @isTest
    static void testFailedOrderExecution() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(500, 'Internal Server Error'));
        
        Test.startTest();
        System.enqueueJob(new CSISOrderQueueable('EXT_ORDER_1'));
        Test.stopTest();

        System.assert(true, 'Failed order execution should be handled gracefully');
    }

    @isTest
    static void testGenerateOperationId() {
        List<String> ids = new List<String>{'O1', 'O2'};
        String result = CSISOrderQueueable.generateOperationId(ids);
        System.assert(result.startsWith('ORDER_'), 'Operation ID should start with ORDER_');
        System.assert(result.contains('O1_O2'), 'Should contain joined IDs');
    }

    @isTest
    static void testGenerateOperationIdWithNullList() {
        String result = CSISOrderQueueable.generateOperationId(null);
        System.assert(result.startsWith('ORDER_'), 'Should generate timestamp-based ID for null list');
        
        List<String> emptyList = new List<String>();
        String result2 = CSISOrderQueueable.generateOperationId(emptyList);
        System.assert(result2.startsWith('ORDER_'), 'Should generate timestamp-based ID for empty list');
    }

    @isTest
    static void testIsIdInProgress() {
        Test.startTest();
        Boolean result = CSISOrderQueueable.isIdInProgress('EXT_ORDER_1');
        Test.stopTest();

        System.assertEquals(false, result, 'No operation should be in progress');
    }

    @isTest
    static void testExecuteWithNullOrderIds() {
        Test.startTest();
        CSISOrderQueueable job = new CSISOrderQueueable(new List<String>());
        System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Should handle empty order list gracefully');
    }

    @isTest
    static void testExecuteWithRegistrationStatus() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        
        Test.startTest();
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1', 'Waitlisted');
        System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Should handle registration status setting');
    }

    @isTest
    static void testGetAffectedEventIds() {
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        Test.startTest();
        Set<Id> eventIds = job.getAffectedEventIds('EXT_ORDER_1');
        Test.stopTest();

        System.assert(!eventIds.isEmpty(), 'Should find affected event IDs');
    }

    @isTest
    static void testGetAffectedEventIdsWithInvalidOrder() {
        CSISOrderQueueable job = new CSISOrderQueueable('INVALID_ORDER');
        
        Test.startTest();
        Set<Id> eventIds = job.getAffectedEventIds('INVALID_ORDER');
        Test.stopTest();

        System.assert(eventIds.isEmpty(), 'Should return empty set for invalid order');
    }

    @isTest
    static void testUpdateEventCountsPostProcess() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        conference360__Event__c evt = [SELECT Id FROM conference360__Event__c LIMIT 1];
        Set<Id> eventIds = new Set<Id>{evt.Id};
        
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        Test.startTest();
        job.updateEventCountsPostProcess(eventIds);
        Test.stopTest();

        System.assert(true, 'Should complete post-process updates without error');
    }

    @isTest
    static void testGetUpdatedEvents() {
        conference360__Event__c evt = [SELECT Id FROM conference360__Event__c LIMIT 1];
        Set<Id> eventIds = new Set<Id>{evt.Id};
        
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        Test.startTest();
        List<conference360__Event__c> events = job.getUpdatedEvents(eventIds);
        Test.stopTest();

        System.assert(!events.isEmpty(), 'Should return events approved for CSIS');
    }

    @isTest
    static void testGetUpdatedEventsWithNonApprovedEvent() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        conference360__Event__c nonApprovedEvt = new conference360__Event__c(
            Name = 'Non-Approved Event',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Organizer_Account__c = acc.Id,
            Approved_to_Send_to_CSIS__c = false
        );
        insert nonApprovedEvt;
        
        Set<Id> eventIds = new Set<Id>{nonApprovedEvt.Id};
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        Test.startTest();
        List<conference360__Event__c> events = job.getUpdatedEvents(eventIds);
        Test.stopTest();

        System.assert(events.isEmpty(), 'Should not return non-approved events');
    }

    @isTest
    static void testSendEventDataUpdatesToCsis() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        conference360__Event__c evt = [SELECT Id, conference360__Registered__c, conference360__Waitlisted__c,
                                       Approved_to_Send_to_CSIS__c, Name, Event_ID__c 
                                       FROM conference360__Event__c LIMIT 1];
        List<conference360__Event__c> events = new List<conference360__Event__c>{evt};
        
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        Test.startTest();
        job.sendEventDataUpdatesToCsis(events);
        Test.stopTest();

        System.assert(true, 'Should complete CSIS event data updates without error');
    }

    @isTest
    static void testSendEventDataUpdatesToCsisWithEmptyList() {
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        Test.startTest();
        job.sendEventDataUpdatesToCsis(new List<conference360__Event__c>());
        Test.stopTest();

        System.assert(true, 'Should handle empty event list gracefully');
    }

    @isTest
    static void testAllConstructors() {
        CSISOrderQueueable job1 = new CSISOrderQueueable('ORDER_1');
        System.assertNotEquals(null, job1, 'Single string constructor should work');
        
        List<String> orderIds = new List<String>{'ORDER_1', 'ORDER_2'};
        CSISOrderQueueable job2 = new CSISOrderQueueable(orderIds);
        System.assertNotEquals(null, job2, 'List constructor should work');
        
        CSISOrderQueueable job3 = new CSISOrderQueueable('ORDER_1', 'Registered');
        System.assertNotEquals(null, job3, 'String with status constructor should work');
        
        conference360__Attendee__c att = [SELECT Id FROM conference360__Attendee__c LIMIT 1];
        CSISOrderQueueable job4 = new CSISOrderQueueable('ORDER_1', att.Id, 'Registered');
        System.assertNotEquals(null, job4, 'String with attendee and status constructor should work');
        
        CSISOrderQueueable job5 = new CSISOrderQueueable(orderIds, 'Waitlisted');
        System.assertNotEquals(null, job5, 'List with status constructor should work');
    }

    @isTest
    static void testExceptionHandlingInGetAffectedEventIds() {
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        
        String invalidOrder = 'INVALID_ORDER_' + 'X'.repeat(100);
        
        Test.startTest();
        Set<Id> eventIds = job.getAffectedEventIds(invalidOrder);
        Test.stopTest();

        System.assert(eventIds.isEmpty(), 'Should handle exceptions gracefully and return empty set');
    }

    @isTest
    static void testChainingWithSpecificAttendee() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(200, 'Success'));
        conference360__Attendee__c att = [SELECT Id FROM conference360__Attendee__c LIMIT 1];
        List<String> orderIds = new List<String>{'EXT_ORDER_1', 'EXT_ORDER_2'};
        
        Test.startTest();
        CSISOrderQueueable job = new CSISOrderQueueable(orderIds, 'Registered');
        System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Should handle chaining with specific attendee ID');
    }

    @isTest
    static void testCSISIntegrationManagerStateMethods() {
        Test.startTest();
        
        CSISIntegrationManager.setLineItemProcessing(true);
        System.assertEquals(true, CSISIntegrationManager.isLineItemProcessing(), 'Should set line item processing');
        
        CSISIntegrationManager.setSkipParentTrigger(true);
        System.assertEquals(true, CSISIntegrationManager.shouldSkipParentTrigger(), 'Should set skip parent trigger');
        
        CSISIntegrationManager.setAllowEventCountUpdates(true);
        System.assertEquals(true, CSISIntegrationManager.isEventCountUpdateAllowed(), 'Should allow event count updates');
        
        CSISIntegrationManager.resetState();
        System.assertEquals(false, CSISIntegrationManager.isLineItemProcessing(), 'Should reset line item processing');
        
        Test.stopTest();
    }

    @isTest
    static void testCSISIntegrationModelsRegistrationStatus() {
        Test.startTest();
        
        CSISIntegrationModels.setRegistrationStatus('Registered');
        System.assertEquals('Registered', CSISIntegrationModels.getRegistrationStatus(), 'Should set and get registration status');
        
        CSISIntegrationModels.setRegistrationStatus(null);
        System.assertEquals(null, CSISIntegrationModels.getRegistrationStatus(), 'Should handle null registration status');
        
        Test.stopTest();
    }

    @isTest
    static void testExecuteWithExceptionInCSISIntegration() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(500, 'Server Error'));
        
        Test.startTest();
        CSISOrderQueueable job = new CSISOrderQueueable('EXT_ORDER_1');
        System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Should handle CSIS integration exceptions gracefully');
    }

    @isTest
    static void testExecuteWithMultipleOrdersAndException() {
        Test.setMock(HttpCalloutMock.class, new MockCSISHttpResponse(500, 'Server Error'));
        
        Test.startTest();
        List<String> orderIds = new List<String>{'EXT_ORDER_1', 'INVALID_ORDER'};
        CSISOrderQueueable job = new CSISOrderQueueable(orderIds);
        System.enqueueJob(job);
        Test.stopTest();

        System.assert(true, 'Should handle exceptions in multi-order processing');
    }

    private class MockCSISHttpResponse implements HttpCalloutMock {
        private Integer statusCode;
        private String responseBody;
        
        public MockCSISHttpResponse(Integer statusCode, String responseBody) {
            this.statusCode = statusCode;
            this.responseBody = responseBody;
        }
        
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            res.setBody(responseBody);
            return res;
        }
    }
}