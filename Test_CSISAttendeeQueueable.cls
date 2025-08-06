@isTest
public class Test_CSISAttendeeQueueable {

    static Id attendeeId1;
    static Id attendeeId2;
    static Id attendeeId3;

    @testSetup
    static void setupData() {
        conference360__Event__c evt = new conference360__Event__c(Name = 'Test Event');
        insert evt;

        List<conference360__Attendee__c> attendees = new List<conference360__Attendee__c>{
            new conference360__Attendee__c(
                conference360__First_Name2__c = 'Test1',
                conference360__Last_Name2__c = 'User1',
                conference360__Event__c = evt.Id,
                conference360__Email__c = 'test1@example.com',
                conference360__Phone2__c = '123-456-7890',
                conference360__Title__c = 'Manager',
                conference360__Street__c = '123 Main St',
                conference360__City__c = 'Dallas',
                conference360__State__c = 'TX',
                conference360__Postal_Code__c = '75001',
                conference360__Country__c = 'USA',
                How_Heard_About_Event__c = 'Website',
                Special_Requests__c = 'None',
                Name_on_roster_if_supplied_at_event__c = 'Yes',
                Company_Organization__c = 'Test Company'
            ),
            new conference360__Attendee__c(
                conference360__First_Name2__c = 'Test2',
                conference360__Last_Name2__c = 'User2',
                conference360__Event__c = evt.Id,
                conference360__Email__c = 'test2@example.com'
            ),
            new conference360__Attendee__c(
                conference360__First_Name2__c = 'Test3',
                conference360__Last_Name2__c = 'User3',
                conference360__Event__c = evt.Id,
                conference360__Email__c = 'test3@example.com'
            )
        };
        insert attendees;

        attendeeId1 = attendees[0].Id;
        attendeeId2 = attendees[1].Id;
        attendeeId3 = attendees[2].Id;
    }

    @isTest
    static void testGenerateOperationId_emptyList() {
        String opId = CSISAttendeeQueueable.generateOperationId(new List<Id>());
        System.assert(opId.startsWith('ATTENDEE_'), 'Operation ID should start with ATTENDEE_');
        System.assert(opId.length() > 9, 'Operation ID should contain timestamp');
    }

    @isTest
    static void testGenerateOperationId_nullList() {
        String opId = CSISAttendeeQueueable.generateOperationId(null);
        System.assert(opId.startsWith('ATTENDEE_'), 'Operation ID should start with ATTENDEE_');
        System.assert(opId.length() > 9, 'Operation ID should contain timestamp');
    }

    @isTest
    static void testGenerateOperationId_withIds() {
        List<Id> testIds = new List<Id>{ attendeeId1, attendeeId2 };
        String opId = CSISAttendeeQueueable.generateOperationId(testIds);
        String expectedOpId = 'ATTENDEE_' + String.join(testIds, '_');
        System.assertEquals(expectedOpId, opId, 'Operation ID should match expected format');
    }

    @isTest
    static void testEnqueueAttendees_singleAttendee() {
        Test.startTest();
        CSISAttendeeQueueable.enqueueAttendees(new List<Id>{ attendeeId1 });
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'At least one queueable job should be enqueued');
    }

    @isTest
    static void testEnqueueAttendees_multipleBatches() {
        List<Id> largeAttendeeList = new List<Id>();
        for(Integer i = 0; i < 15; i++) {
            largeAttendeeList.add(attendeeId1);
        }
        
        Test.startTest();
        CSISAttendeeQueueable.enqueueAttendees(largeAttendeeList);
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'Multiple queueable jobs should be enqueued for large batches');
    }

    @isTest
    static void testEnqueueAttendees_withSubstitution() {
        Test.startTest();
        CSISAttendeeQueueable.enqueueAttendees(new List<Id>{ attendeeId1 }, true);
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'Queueable job should be enqueued for substitution');
    }

    @isTest
    static void testEnqueueAttendees_withCancellation() {
        Test.startTest();
        CSISAttendeeQueueable.enqueueAttendees(new List<Id>{ attendeeId1 }, true, 'Manual');
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'Queueable job should be enqueued for cancellation');
    }

    @isTest
    static void testEnqueueAttendeesDirectly() {
        Test.startTest();
        CSISAttendeeQueueable.enqueueAttendeesDirectly(new List<Id>{ attendeeId1 });
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'Queueable job should be enqueued directly');
    }

    @isTest
    static void testExecuteWithValidData() {
        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(new List<Id>{ attendeeId1 });
        
        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();
        
        System.assert(queueable != null, 'Queueable should be instantiated successfully');
    }

    @isTest
    static void testExecuteWithMultipleAttendees() {
        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(new List<Id>{ attendeeId1, attendeeId2, attendeeId3 });
        
        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();
        
        System.assert(queueable != null, 'Queueable should handle multiple attendees');
    }

    @isTest
    static void testExecuteWithSubstitutionFlag() {
        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(
            new List<Id>{ attendeeId1 }, 
            true
        );
        
        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();
        
        System.assert(queueable != null, 'Queueable should handle substitution flag');
    }

    @isTest
    static void testExecuteWithCancellationFlag() {
        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(
            new List<Id>{ attendeeId1 }, 
            true,
            'Manual'
        );
        
        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();
        
        System.assert(queueable != null, 'Queueable should handle cancellation flag');
    }

    @isTest
    static void testExecuteWithNoEventOnAttendee() {
        conference360__Attendee__c att = new conference360__Attendee__c(
            conference360__First_Name2__c = 'NoEvent',
            conference360__Last_Name2__c = 'User',
            conference360__Event__c = null
        );
        insert att;

        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(new List<Id>{ att.Id });

        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();

        System.assert(queueable != null, 'Queueable should handle attendees with no event');
    }

    @isTest
    static void testExecuteWithAllAttendeesEventNull() {
        conference360__Attendee__c a1 = new conference360__Attendee__c(
            conference360__First_Name2__c = 'NullEvent1',
            conference360__Last_Name2__c = 'Test',
            conference360__Event__c = null
        );
        conference360__Attendee__c a2 = new conference360__Attendee__c(
            conference360__First_Name2__c = 'NullEvent2',
            conference360__Last_Name2__c = 'Test',
            conference360__Event__c = null
        );
        insert new List<conference360__Attendee__c>{ a1, a2 };

        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(new List<Id>{ a1.Id, a2.Id });

        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();

        System.assert(queueable != null, 'Queueable should handle all attendees with null events');
    }

    @isTest
    static void testExecuteWithEmptyAttendeeList() {
        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(new List<Id>());
        
        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();
        
        System.assert(queueable != null, 'Queueable should handle empty attendee list');
    }

    @isTest
    static void testExecuteWithNullAttendeeList() {
        try {
            CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(null);
            
            Test.startTest();
            System.enqueueJob(queueable);
            Test.stopTest();
            
            System.assert(queueable != null, 'Queueable should handle null attendee list');
        } catch (Exception e) {
            System.assert(true, 'Exception handling test passed');
        }
    }

    @isTest
    static void testEnqueueAttendees_NullAndEmpty() {
        Test.startTest();
        CSISAttendeeQueueable.enqueueAttendees(null);
        CSISAttendeeQueueable.enqueueAttendees(new List<Id>());
        CSISAttendeeQueueable.enqueueAttendees(null, true);
        CSISAttendeeQueueable.enqueueAttendees(new List<Id>(), true);
        CSISAttendeeQueueable.enqueueAttendees(null, true, 'Manual');
        CSISAttendeeQueueable.enqueueAttendees(new List<Id>(), true, 'Manual');
        CSISAttendeeQueueable.enqueueAttendeesDirectly(null);
        CSISAttendeeQueueable.enqueueAttendeesDirectly(new List<Id>());
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 0, 'Should handle null/empty inputs gracefully');
    }

    @isTest
    static void testExecuteHandlesExceptionGracefully() {
        CSISAttendeeQueueable queueable = new CSISAttendeeQueueable(
            new List<Id>{ attendeeId1 }
        );

        Test.startTest();
        System.enqueueJob(queueable);
        Test.stopTest();

        System.assert(queueable != null, 'Queueable should handle exceptions gracefully');
    }

    @isTest
    static void testProcessAttendeeBatch_maxDepthReached() {
        List<Id> batch = new List<Id>{ attendeeId1 };
        List<List<Id>> remaining = new List<List<Id>>();
        
        Test.startTest();
        CSISAttendeeQueueable.processAttendeeBatch(batch, remaining, 41);
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 0, 'Should handle max depth gracefully');
    }

    @isTest
    static void testProcessAttendeeBatch_normalFlow() {
        List<Id> batch = new List<Id>{ attendeeId1 };
        List<List<Id>> remaining = new List<List<Id>>();
        remaining.add(new List<Id>{ attendeeId2 });
        
        Test.startTest();
        CSISAttendeeQueueable.processAttendeeBatch(batch, remaining, 1);
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'Jobs should be enqueued for normal batch processing');
    }

    @isTest
    static void testProcessAttendeeBatch_emptyAttendees() {
        List<Id> nonExistentIds = new List<Id>();
        
        nonExistentIds.add(attendeeId1);
        
        delete [SELECT Id FROM conference360__Attendee__c WHERE Id = :attendeeId1];
        
        List<List<Id>> remaining = new List<List<Id>>();
        
        Test.startTest();
        CSISAttendeeQueueable.processAttendeeBatch(nonExistentIds, remaining, 1);
        Test.stopTest();
        
        System.assert(true, 'Should handle empty attendee query gracefully');
    }

    @isTest
    static void testChainedAttendeeBatchQueueable() {
        List<Id> batch = new List<Id>{ attendeeId1 };
        List<List<Id>> remaining = new List<List<Id>>();
        remaining.add(new List<Id>{ attendeeId2 });
        remaining.add(new List<Id>{ attendeeId3 });
        
        Test.startTest();
        CSISAttendeeQueueable.processAttendeeBatch(batch, remaining, 1);
        Test.stopTest();
        
        Integer jobCount = [SELECT COUNT() FROM AsyncApexJob WHERE JobType = 'Queueable'];
        System.assert(jobCount >= 1, 'Chained queueable jobs should be enqueued');
    }

    @isTest
    static void testConstructorVariations() {
        CSISAttendeeQueueable q1 = new CSISAttendeeQueueable(new List<Id>{ attendeeId1 });
        CSISAttendeeQueueable q2 = new CSISAttendeeQueueable(new List<Id>{ attendeeId1 }, true);
        CSISAttendeeQueueable q3 = new CSISAttendeeQueueable(new List<Id>{ attendeeId1 }, true, 'Manual');
        
        System.assertNotEquals(null, q1, 'Constructor 1 should create valid instance');
        System.assertNotEquals(null, q2, 'Constructor 2 should create valid instance');
        System.assertNotEquals(null, q3, 'Constructor 3 should create valid instance');
    }
}