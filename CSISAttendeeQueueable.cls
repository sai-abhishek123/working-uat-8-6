public class CSISAttendeeQueueable extends CSISBaseQueueable {
    private List<Id> attendeeIds;
    private Boolean isSubstitution = false;
    private Boolean isCancellation = false;

    public CSISAttendeeQueueable(List<Id> attendeeIds) {
        super(generateOperationId(attendeeIds), 'ATTENDEE');
        this.attendeeIds = attendeeIds;
    }
    
    public CSISAttendeeQueueable(List<Id> attendeeIds, Boolean isSubstitution) {
        super(generateOperationId(attendeeIds), 'ATTENDEE');
        this.attendeeIds = attendeeIds;
        this.isSubstitution = isSubstitution;
    }

    public CSISAttendeeQueueable(List<Id> attendeeIds, Boolean isCancellation, String cancelType) {
        super(generateOperationId(attendeeIds), 'ATTENDEE');
        this.attendeeIds = attendeeIds;
        this.isCancellation = isCancellation;
    }
    
    @TestVisible
    private static String generateOperationId(List<Id> attendeeIds) {
        if (attendeeIds == null || attendeeIds.isEmpty()) {
            return 'ATTENDEE_' + DateTime.now().getTime();
        }
        
        return 'ATTENDEE_' + String.join(attendeeIds, '_');
    }
    
    public override void execute(QueueableContext context) {
        String operationKey = 'ATTENDEE_BATCH_' + String.join(attendeeIds, '_');
        
        if (CSISIntegrationManager.isOperationInProgress(operationKey)) {
            // System.debug('Skipping duplicate attendee queueable: ' + operationKey);
            clearOperation(operationId);
            return;
        }
        
        CSISIntegrationManager.startOperation(operationKey);
        
        try {
            if (attendeeIds == null || attendeeIds.isEmpty()) {
                clearOperation(operationId);
                return;
            }
            
            List<Id> attendeesToProcess = new List<Id>();
            for (Id attendeeId : attendeeIds) {
                if (!CSISIntegrationManager.isAttendeeBeingProcessed(attendeeId)) {
                    attendeesToProcess.add(attendeeId);
                    CSISIntegrationManager.markAttendeeAsProcessing(attendeeId);
                } 
                // else {
                //     System.debug('Skipping attendee already in progress: ' + attendeeId);
                // }
            }
            
            if (attendeesToProcess.isEmpty()) {
                // System.debug('No attendees to process - all already in progress');
                clearOperation(operationId);
                return;
            }
            
            List<conference360__Attendee__c> attendees = [
                SELECT Id, conference360__Event__c, Transfer_From_Attendee__c,
                       conference360__Registration_Status__c, conference360__First_Name2__c,
                       conference360__Last_Name2__c, conference360__Email__c, conference360__Phone2__c,
                       conference360__Title__c, conference360__Street__c, conference360__City__c,
                       conference360__State__c, conference360__Postal_Code__c, conference360__Country__c,
                       Computed_Id__c, conference360__Account__c, conference360__Event_Item__c,
                       conference360__Sales_Document__c, How_Heard_About_Event__c, Special_Requests__c,
                       Name_on_roster_if_supplied_at_event__c, Company_Organization__c
                FROM conference360__Attendee__c
                WHERE Id IN :attendeesToProcess
            ];
            
            if (attendees.isEmpty()) {
                clearOperation(operationId);
                return;
            }
            
            Set<Id> eventIds = new Set<Id>();
            for (conference360__Attendee__c attendee : attendees) {
                if (attendee.conference360__Event__c != null) {
                    eventIds.add(attendee.conference360__Event__c);
                }
            }
            
            if (eventIds.isEmpty()) {
                clearOperation(operationId);
                return;
            }
            
            if (isSubstitution || isCancellation) {
                CSISIntegrationManager.setLineItemProcessing(true);
            }
            
            // Get the events for the attendees being processed
            List<conference360__Event__c> eventsForAttendees = [
                SELECT Id, Name, externalId__c, Department__r.ATP_Id__c, Fiscal_Year__c,
                       conference360__Event_Start_Date__c, conference360__Event_End_Date__c,
                       Course_Offering__r.SectionNumber, conference360__Status__c, L3__c, Event_ID__c,
                       Custom_Event_Page_URL__c, conference360__Organizer_Account__r.Computed_ID__c,
                       conference360__Registered__c, conference360__Waitlisted__c,
                       Approved_to_Send_to_CSIS__c
                FROM conference360__Event__c
                WHERE Id IN :eventIds
                AND Approved_to_Send_to_CSIS__c = true
            ];
            
            // Send attendees WITH their events and order data to CSIS
            Boolean success = false;
            if (!eventsForAttendees.isEmpty()) {
                success = CSISIntegration.sendEventsWithJWT(eventsForAttendees, new Set<Id>(attendeesToProcess), true);
            } else {
                // Fallback to attendee-only if no approved events found
                success = CSISIntegration.sendAttendeesToCsis(attendeesToProcess);
            }
            
            // if (success) {
            //     System.debug('Successfully sent ' + attendeesToProcess.size() + ' attendees to CSIS');
            // } else {
            //     System.debug('Failed to send attendees to CSIS');
            // }
            
            clearOperation(operationId); 
            
        } catch (Exception ex) {
            handleError(ex, 'Attendees: ' + attendeeIds.size());
        } finally {
            CSISIntegrationManager.endOperation(operationKey);
        }
    }
    
    public static void enqueueAttendees(List<Id> attendeeIds) {
        if (attendeeIds == null || attendeeIds.isEmpty()) {
            return;
        }
        
        Integer MAX_ATTENDEES_PER_BATCH = 10;
        List<List<Id>> attendeeBatches = new List<List<Id>>();
        List<Id> currentBatch = new List<Id>();

        for (Id attendeeId : attendeeIds) {
            currentBatch.add(attendeeId);
            if (currentBatch.size() >= MAX_ATTENDEES_PER_BATCH) {
                attendeeBatches.add(currentBatch);
                currentBatch = new List<Id>();
            }
        }
        if (!currentBatch.isEmpty()) {
            attendeeBatches.add(currentBatch);
        }

        if (!attendeeBatches.isEmpty()) {
            List<Id> firstBatch = attendeeBatches.remove(0);
            processAttendeeBatch(firstBatch, attendeeBatches, 1);
        }
    }
    
    public static void enqueueAttendees(List<Id> attendeeIds, Boolean isSubstitution) {
        if (attendeeIds == null || attendeeIds.isEmpty()) {
            return;
        }
        
        System.enqueueJob(new CSISAttendeeQueueable(attendeeIds, isSubstitution));
    }
    
    public static void enqueueAttendees(List<Id> attendeeIds, Boolean isCancellation, String cancelType) {
        if (attendeeIds == null || attendeeIds.isEmpty()) {
            return;
        }
        
        System.enqueueJob(new CSISAttendeeQueueable(attendeeIds, isCancellation, cancelType));
    }
    
    public static void enqueueAttendeesDirectly(List<Id> attendeeIds) {
        if (attendeeIds == null || attendeeIds.isEmpty()) {
            return;
        }
        
        System.enqueueJob(new CSISAttendeeQueueable(attendeeIds));
    }
    
    @TestVisible
    private static void processAttendeeBatch(List<Id> attendeeIdBatch, List<List<Id>> remainingBatches, Integer depth) {
        if (depth > 40) {
            // System.debug(LoggingLevel.WARN, 'Maximum queue depth reached for attendees. Aborting further chaining.');
            return;
        }

        List<conference360__Attendee__c> attendees = [
            SELECT Id, conference360__Event__c, Transfer_From_Attendee__c,
                   conference360__Registration_Status__c, conference360__First_Name2__c,
                   conference360__Last_Name2__c, conference360__Email__c, conference360__Phone2__c,
                   conference360__Title__c, conference360__Street__c, conference360__City__c,
                   conference360__State__c, conference360__Postal_Code__c, conference360__Country__c,
                   Computed_Id__c, conference360__Account__c, conference360__Event_Item__c,
                   conference360__Sales_Document__c, How_Heard_About_Event__c, Special_Requests__c,
                   Name_on_roster_if_supplied_at_event__c, Company_Organization__c
            FROM conference360__Attendee__c
            WHERE Id IN :attendeeIdBatch
        ];

        if (!attendees.isEmpty()) {
            System.enqueueJob(new CSISAttendeeQueueable(attendeeIdBatch));

            if (!remainingBatches.isEmpty()) {
                List<Id> nextBatch = remainingBatches.remove(0);
                List<List<Id>> clonedRemaining = new List<List<Id>>(remainingBatches);

                System.enqueueJob(
                    new ChainedAttendeeBatchQueueable(
                        nextBatch,
                        clonedRemaining,
                        depth + 1
                    )
                );
            }
        } 
        // else {
        //     System.debug(LoggingLevel.WARN, 'No attendees found for current batch. Stopping chaining.');
        // }
    }

    @TestVisible
    private class ChainedAttendeeBatchQueueable implements Queueable {
        private List<Id> attendeeIdBatch;
        private List<List<Id>> remainingBatches;
        private Integer depth;

        public ChainedAttendeeBatchQueueable(List<Id> attendeeIdBatch, List<List<Id>> remainingBatches, Integer depth) {
            this.attendeeIdBatch = attendeeIdBatch;
            this.remainingBatches = remainingBatches;
            this.depth = depth;
        }

        public void execute(QueueableContext context) {
            CSISAttendeeQueueable.processAttendeeBatch(attendeeIdBatch, remainingBatches, depth);
        }
    }
}