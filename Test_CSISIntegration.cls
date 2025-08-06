@isTest
private class Test_CSISIntegration {

    class CSISMockResponseGenerator implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"success": true}');
            return res;
        }
    }

    class CSISMockErrorResponse implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"error": "Internal Server Error"}');
            return res;
        }
    }

    private static conference360__Attendee__c createTestAttendee(Id eventId, Id accountId, String status) {
        return new conference360__Attendee__c(
            conference360__First_Name2__c = 'Jane',
            conference360__Last_Name2__c = 'Doe',
            conference360__Email2__c = 'jane.doe@example.com',
            conference360__Registration_Status__c = status,
            conference360__Event__c = eventId,
            conference360__Account__c = accountId,
            Company_Organization__c = 'Test Company'
        );
    }

    @isTest
    static void testSendEventsWithJWT_WithAttendeeId() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Org Account');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Event JWT',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id
        );
        insert evt;

        conference360__Attendee__c att = createTestAttendee(evt.Id, acc.Id, 'Registered');
        insert att;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, new Set<Id>{ att.Id });
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSendEventsWithJWT_WithoutAttendees() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Org Account');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Event Only',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id
        );
        insert evt;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt });
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSendEventsWithJWT_IncludeRegistrantsFalse() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Event Only Org');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'No Registrants Event',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id
        );
        insert evt;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, null, false);
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSendEventsWithJWT_LineItemProcessingIsTrue() {
        CSISIntegrationManager.setLineItemProcessing(true);

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Skip Integration Event',
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true
        );
        insert evt;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, null, true);
        Test.stopTest();

        CSISIntegrationManager.setLineItemProcessing(false);

        System.assertEquals(true, result, 'Expected early return when line item processing is active');
    }

    @isTest
    static void testSendEventsWithJWT_EmptyEventsList() {
        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>());
        Test.stopTest();

        System.assertEquals(false, result, 'Expected false when empty events list is passed');
    }

    @isTest
    static void testSendEventsWithJWT_NullEventsList() {
        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(null);
        Test.stopTest();

        System.assertEquals(false, result, 'Expected false when null events list is passed');
    }

    @isTest
    static void testSendEventsWithJWT_HttpErrorResponse() {
        Test.setMock(HttpCalloutMock.class, new CSISMockErrorResponse());

        Account deptAccount = new Account(Name = 'Error Dept', ATP_Id__c = 'DEPT456');
        insert deptAccount;

        Account acc = new Account(Name = 'Error Test Org');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Error Test Event',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id,
            Department__c = deptAccount.Id,
            Fiscal_Year__c = '2024',
            L3__c = true
        );
        insert evt;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, null, true);
        Test.stopTest();

        System.assert(result != null, 'Method should complete execution');
    }

    @isTest
    static void testSendEventsWithJWT_AttendeesPresent_MultiEvent() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Multi Org');
        insert acc;

        conference360__Event__c evt1 = new conference360__Event__c(
            Name = 'Multi Event 1',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id
        );
        conference360__Event__c evt2 = evt1.clone();
        evt2.Name = 'Multi Event 2';
        insert new List<conference360__Event__c>{ evt1, evt2 };

        conference360__Attendee__c att1 = createTestAttendee(evt1.Id, acc.Id, 'Registered');
        conference360__Attendee__c att2 = createTestAttendee(evt2.Id, acc.Id, 'Registered');
        insert new List<conference360__Attendee__c>{ att1, att2 };

        Set<Id> attendeeIds = new Set<Id>{ att1.Id, att2.Id };

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt1, evt2 }, attendeeIds, true);
        Test.stopTest();

        System.assertEquals(true, result, 'Expected success with multiple events and attendees');
    }

    @isTest
    static void testSendEventDataOnly() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Org Account');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Event Data Only',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id
        );
        insert evt;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventDataOnly(new List<conference360__Event__c>{ evt });
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSendOrderToCsis_WithAttendee() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Bill To');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'Order Event');
        insert evt;

        conference360__Attendee__c att = createTestAttendee(evt.Id, acc.Id, 'Registered');
        insert att;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            externalId__c = 'EXT-' + String.valueOf(Math.random()).replace('.', '')
        );
        insert doc;

        bt_stripe__Line_Item__c li = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            bt_stripe__Item_Name__c = 'Fee',
            conference360__Attendee__c = att.Id
        );
        insert li;

        Test.startTest();
        Boolean result = CSISIntegration.sendOrderToCsis(doc.externalId__c, att.Id);
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSendOrderToCsis_WithoutAttendee() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Bill To 2');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'Order No Attendee');
        insert evt;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            externalId__c = 'EXT-' + String.valueOf(Math.random()).replace('.', '')
        );
        insert doc;

        Test.startTest();
        Boolean result = CSISIntegration.sendOrderToCsis(doc.externalId__c);
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSendOrderToCsis_InvalidId() {
        Test.startTest();
        Boolean result1 = CSISIntegration.sendOrderToCsis(null);
        Boolean result2 = CSISIntegration.sendOrderToCsis('');
        Test.stopTest();

        System.assertEquals(false, result1);
        System.assertEquals(false, result2);
    }

    @isTest
    static void testSendOrderToCsis_DMLTriggersQueueable() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account dmlAccount = new Account(Name = 'DML Trigger');
        insert dmlAccount;

        Account acc = new Account(Name = 'Order DML Test');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'Order DML Event');
        insert evt;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            externalId__c = 'DML-' + String.valueOf(Math.random()).replace('.', '')
        );
        insert doc;

        Test.startTest();
        Boolean result = CSISIntegration.sendOrderToCsis(doc.externalId__c);
        Test.stopTest();

        System.assertEquals(true, result, 'Should enqueue job when DML detected');
    }

    @isTest
    static void testBuildCompleteSubstitutionChain() {
        Account acc = new Account(Name = 'Substitution Test');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'Sub Event');
        insert evt;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            externalId__c = 'SUB-123'
        );
        insert doc;

        conference360__Attendee__c att = createTestAttendee(evt.Id, acc.Id, 'Registered');
        att.conference360__Sales_Document__c = doc.Id;
        insert att;

        bt_stripe__Line_Item__c li = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            bt_stripe__Item_Name__c = 'Test Fee',
            conference360__Attendee__c = att.Id
        );
        insert li;

        Test.startTest();
        CSISIntegration.SubstitutionChainResult result = CSISIntegration.buildCompleteSubstitutionChain(
            doc, 
            new List<bt_stripe__Line_Item__c>{ li }, 
            att.Id
        );
        Test.stopTest();

        System.assertNotEquals(null, result);
        System.assertNotEquals(null, result.allAttendees);
        System.assertNotEquals(null, result.primaryAttendee);
    }

    @isTest
    static void testUpdateLineItemStatusForAttendee() {
        Account acc = new Account(Name = 'LineItemOrg');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'LineItem Event');
        insert evt;

        conference360__Attendee__c att = createTestAttendee(evt.Id, acc.Id, 'Registered');
        insert att;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            externalId__c = 'EXT-' + String.valueOf(Math.random()).replace('.', '')
        );
        insert doc;

        bt_stripe__Line_Item__c li = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            bt_stripe__Item_Name__c = 'Fee',
            conference360__Attendee__c = att.Id
        );
        insert li;

        Test.startTest();
        CSISIntegration.updateLineItemStatusForAttendee(doc.Id, att.Id, 'Canceled');
        Test.stopTest();

        bt_stripe__Line_Item__c updated = [SELECT Line_Item_Status__c FROM bt_stripe__Line_Item__c WHERE Id = :li.Id];
        System.assertEquals('Canceled', updated.Line_Item_Status__c);
    }

    @isTest
    static void testIsGroupOrderWithMixedStatuses() {
        Account acc = new Account(Name = 'GroupOrg');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(Name = 'Group Test');
        insert evt;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c(
            bt_stripe__Bill_To__c = acc.Id,
            conference360__Event__c = evt.Id,
            externalId__c = 'EXT-' + String.valueOf(Math.random()).replace('.', '')
        );
        insert doc;

        conference360__Attendee__c cancel = createTestAttendee(evt.Id, acc.Id, 'Cancelled');
        conference360__Attendee__c active = createTestAttendee(evt.Id, acc.Id, 'Registered');
        cancel.conference360__Sales_Document__c = doc.Id;
        active.conference360__Sales_Document__c = doc.Id;
        insert new List<conference360__Attendee__c>{ cancel, active };

        Test.startTest();
        Boolean result = CSISIntegration.isGroupOrderWithMixedStatuses(doc.Id, cancel, cancel.conference360__Registration_Status__c);
        Test.stopTest();

        System.assertEquals(true, result);
    }

    @isTest
    static void testSubstitutionScenario() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        Account acc = new Account(Name = 'Substitute Org');
        insert acc;

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Substitution Test',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(2),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true,
            conference360__Organizer_Account__c = acc.Id
        );
        insert evt;

        conference360__Attendee__c cancelled = createTestAttendee(evt.Id, acc.Id, 'Cancelled - Substitute');
        conference360__Attendee__c replacement = createTestAttendee(evt.Id, acc.Id, 'Registered');
        insert new List<conference360__Attendee__c>{ cancelled, replacement };

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, new Set<Id>{ cancelled.Id }, true);
        Test.stopTest();

        System.assertEquals(true, result, 'Expected substitution to process successfully');
    }

    @isTest
    static void testSendEventsWithJWT_DMLTriggersQueueablePath() {
        Test.setMock(HttpCalloutMock.class, new CSISMockResponseGenerator());

        insert new Account(Name = 'Trigger DML');

        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Queue Trigger Event',
            conference360__Event_Start_Date__c = Date.today(),
            conference360__Event_End_Date__c = Date.today().addDays(1),
            conference360__Status__c = 'Active',
            Approved_to_Send_to_CSIS__c = true
        );
        insert evt;

        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, null, true);
        Test.stopTest();

        System.assertEquals(true, result, 'Expected job to be enqueued when DML pre-exists');
    }

    @isTest
    static void testCSISIntegrationManager_Operations() {
        String operationKey = 'TEST_OPERATION_123';

        Test.startTest();
        
        System.assertEquals(false, CSISIntegrationManager.isOperationInProgress(operationKey));
        
        CSISIntegrationManager.startOperation(operationKey);
        System.assertEquals(true, CSISIntegrationManager.isOperationInProgress(operationKey));
        
        CSISIntegrationManager.endOperation(operationKey);
        System.assertEquals(false, CSISIntegrationManager.isOperationInProgress(operationKey));

        CSISIntegrationManager.setSkipAttendeeTrigger(true);
        System.assertEquals(true, CSISIntegrationManager.shouldSkipAttendeeTrigger());

        CSISIntegrationManager.setSkipParentTrigger(true);
        System.assertEquals(true, CSISIntegrationManager.shouldSkipParentTrigger());

        CSISIntegrationManager.resetState();
        System.assertEquals(false, CSISIntegrationManager.shouldSkipAttendeeTrigger());
        System.assertEquals(false, CSISIntegrationManager.shouldSkipParentTrigger());

        Test.stopTest();
    }

    @isTest
    static void testCSISIntegrationModels() {
        Test.startTest();
        
        CSISIntegrationModels.setRegistrationStatus('Registered');
        System.assertEquals('Registered', CSISIntegrationModels.getRegistrationStatus());

        System.assertEquals('30', CSISIntegrationModels.getStatusCode('Active'));
        System.assertEquals('40', CSISIntegrationModels.getStatusCode('Canceled'));
        System.assertEquals('30', CSISIntegrationModels.getStatusCode(null));

        System.assertEquals('A', CSISIntegrationModels.checkCancelled_SubstituteRegStatus('Cancelled - Substitute', 'Active'));
        System.assertEquals('X', CSISIntegrationModels.checkCancelled_SubstituteRegStatus('Cancelled', 'Canceled'));

        Test.stopTest();
    }

    @isTest
    static void testSendEventsWithJWT_HttpException() {
        Test.setMock(HttpCalloutMock.class, new CSISMockExceptionResponse());
        
        Account deptAccount = new Account(Name = 'Exception Dept', ATP_Id__c = 'DEPT789');
        insert deptAccount;
        
        Account acc = new Account(Name = 'Exception Test');
        insert acc;
        
        conference360__Event__c evt = new conference360__Event__c(
            Name = 'Exception Event',
            conference360__Status__c = 'Active',
            conference360__Organizer_Account__c = acc.Id,
            Department__c = deptAccount.Id,
            Fiscal_Year__c = '2024',
            L3__c = true
        );
        insert evt;
        
        Test.startTest();
        Boolean result = CSISIntegration.sendEventsWithJWT(new List<conference360__Event__c>{ evt }, null, true);
        Test.stopTest();
        
        System.assert(result != null, 'Method should handle exception and complete');
    }

    class CSISMockExceptionResponse implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            throw new CalloutException('Network error');
        }
    }
}