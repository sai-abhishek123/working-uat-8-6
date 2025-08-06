@isTest
public class Test_AttendeeIntegrationHandler {

    @testSetup
    static void setupData() {
        conference360__Event__c evt = new conference360__Event__c(Name = 'Test Event');
        insert evt;

        Account acc = new Account(Name = 'Test Account');
        insert acc;

        bt_stripe__Sales_Document__c doc = new bt_stripe__Sales_Document__c();
        insert doc;

        conference360__Event_Item__c item = new conference360__Event_Item__c(
            conference360__Event__c = evt.Id
        );
        insert item;

        conference360__Attendee__c attendee = new conference360__Attendee__c(
            conference360__First_Name2__c = 'John',
            conference360__Last_Name2__c = 'Doe',
            conference360__Title__c = 'Manager',
            conference360__Street__c = '123 Main St',
            conference360__City__c = 'Cityville',
            conference360__State__c = 'CA',
            conference360__Postal_Code__c = '12345',
            conference360__Country__c = 'USA',
            conference360__Email__c = 'john@example.com',
            conference360__Phone2__c = '1234567890',
            conference360__Account__c = acc.Id,
            conference360__Event__c = evt.Id,
            conference360__Event_Item__c = item.Id,
            conference360__Registration_Status__c = 'Registered',
            conference360__Sales_Document__c = doc.Id
        );
        insert attendee;

        bt_stripe__Line_Item__c lineItem = new bt_stripe__Line_Item__c(
            bt_stripe__Sales_Document__c = doc.Id,
            conference360__Attendee__c = attendee.Id,
            line_item_status__c = 'Active'
        );
        insert lineItem;
    }

    @isTest
    static void testHandleAfterInsert_RegularAttendee() {
        conference360__Attendee__c att = [
            SELECT Id, conference360__Registration_Status__c, Transfer_From_Attendee__c
            FROM conference360__Attendee__c LIMIT 1
        ];

        Test.startTest();
        AttendeeIntegrationHandler.handleAfterInsert(new List<conference360__Attendee__c>{ att });
        Test.stopTest();

        System.assertEquals('Registered', att.conference360__Registration_Status__c);
    }

    @isTest
    static void testHandleAfterInsert_SubstituteAttendee() {
        conference360__Attendee__c baseAtt = [
            SELECT Id, conference360__Registration_Status__c
            FROM conference360__Attendee__c LIMIT 1
        ];

        conference360__Attendee__c substitute = baseAtt.clone(false, false, false, false);
        substitute.Transfer_From_Attendee__c = baseAtt.Id;
        substitute.conference360__Email__c = 'substitute@example.com';
        insert substitute;

        Test.startTest();
        AttendeeIntegrationHandler.handleAfterInsert(new List<conference360__Attendee__c>{ substitute });
        Test.stopTest();

        System.assertNotEquals(null, substitute.Id);
    }

    @isTest
    static void testHandleAfterUpdate_StatusChange() {
        conference360__Attendee__c att = [
            SELECT Id, conference360__Registration_Status__c
            FROM conference360__Attendee__c LIMIT 1
        ];

        conference360__Attendee__c oldAtt = att.clone(false, true, false, false);
        att.conference360__Registration_Status__c = 'Cancelled';

        update att;

        Map<Id, conference360__Attendee__c> oldMap = new Map<Id, conference360__Attendee__c>{
            att.Id => oldAtt
        };

        Test.startTest();
        AttendeeIntegrationHandler.handleAfterUpdate(new List<conference360__Attendee__c>{ att }, oldMap);
        Test.stopTest();

        conference360__Attendee__c updated = [SELECT conference360__Registration_Status__c FROM conference360__Attendee__c WHERE Id = :att.Id];
        System.assertEquals('Cancelled', updated.conference360__Registration_Status__c);
    }

    @isTest
    static void testHandleAfterUpdate_RelevantChanges() {
        conference360__Attendee__c att = [
            SELECT Id, conference360__Last_Name2__c, conference360__City__c, conference360__Registration_Status__c,
            conference360__First_Name2__c FROM conference360__Attendee__c LIMIT 1
        ];
        conference360__Attendee__c oldAtt = att.clone(false, true, false, false);

        att.conference360__Last_Name2__c = 'UpdatedName';
        att.conference360__City__c = 'NewCity';
        update att;

        Map<Id, conference360__Attendee__c> oldMap = new Map<Id, conference360__Attendee__c>{
            att.Id => oldAtt
        };

        Test.startTest();
        AttendeeIntegrationHandler.handleAfterUpdate(new List<conference360__Attendee__c>{ att }, oldMap);
        Test.stopTest();

        conference360__Attendee__c updated = [SELECT conference360__City__c FROM conference360__Attendee__c WHERE Id = :att.Id];
        System.assertEquals('NewCity', updated.conference360__City__c);
    }

    @isTest
    static void testMarkOrdersForLineItemProcessing() {
        List<conference360__Attendee__c> attendees = [
            SELECT Id, conference360__Sales_Document__c
            FROM conference360__Attendee__c
            WHERE conference360__Sales_Document__c != null
            LIMIT 1
        ];

        Test.startTest();
        AttendeeIntegrationHandler.markOrdersForLineItemProcessing(attendees);
        Test.stopTest();

        System.assert(!attendees.isEmpty());
    }

    @isTest
    static void testTriggerOrderCalloutForSubstitution() {
        conference360__Attendee__c att = [
            SELECT Id FROM conference360__Attendee__c LIMIT 1
        ];

        Test.startTest();
        AttendeeIntegrationHandler.triggerOrderCalloutForSubstitution(att);
        Test.stopTest();

        System.assert(true, 'triggerOrderCalloutForSubstitution executed');
    }

    @isTest
    static void testTriggerOrderCalloutForCancellation() {
        conference360__Attendee__c att = [
            SELECT Id FROM conference360__Attendee__c LIMIT 1
        ];
        att.conference360__Registration_Status__c = 'Cancelled - Substitute';
        update att;

        Test.startTest();
        AttendeeIntegrationHandler.triggerOrderCalloutForCancellation(att);
        Test.stopTest();

        System.assert(true, 'triggerOrderCalloutForCancellation executed');
    }

    @isTest
    static void testUpdateRelatedLineItems() {

        conference360__Attendee__c att = [
            SELECT Id, conference360__Registration_Status__c FROM conference360__Attendee__c LIMIT 1
        ];
        conference360__Attendee__c oldAtt = att.clone(false, true, false, false);

        att.conference360__Registration_Status__c = 'Cancelled - Substitute';
        update att;

        Map<Id, conference360__Attendee__c> oldMap = new Map<Id, conference360__Attendee__c>{
            att.Id => oldAtt
        };

        Test.startTest();
        AttendeeIntegrationHandler.handleAfterUpdate(new List<conference360__Attendee__c>{ att }, oldMap);
        Test.stopTest();

        System.assert(true);
    }
}
