public class CSISOrderQueueable extends CSISBaseQueueable {
    private List<String> orderExternalIds;
    private String registrationStatus;
    private Id specificAttendeeId;
    
    @TestVisible
    private static String generateOperationId(List<String> orderExternalIds) {
        if (orderExternalIds == null || orderExternalIds.isEmpty()) {
            return 'ORDER_' + DateTime.now().getTime();
        }
        
        return 'ORDER_' + String.join(orderExternalIds, '_');
    }
    
    public CSISOrderQueueable(String orderExternalId) {
        this(new List<String>{orderExternalId}, null);
    }
     
    public CSISOrderQueueable(List<String> orderExternalIds) {
        this(orderExternalIds, null);
    }
    
    public CSISOrderQueueable(String orderExternalId, String registrationStatus) {
        this(new List<String>{orderExternalId}, registrationStatus);
    }
    
    public CSISOrderQueueable(String orderExternalId, Id attendeeId, String registrationStatus) {
        this(new List<String>{orderExternalId}, registrationStatus);
        this.specificAttendeeId = attendeeId;
    }
    
    public CSISOrderQueueable(List<String> orderExternalIds, String registrationStatus) {
        super(generateOperationId(orderExternalIds), 'ORDER');
        this.orderExternalIds = orderExternalIds;
        this.registrationStatus = registrationStatus;
    }
    
    public static Boolean isIdInProgress(String externalId) {
        return isOperationInProgress('ORDER_' + externalId);
    }
    
    public override void execute(QueueableContext context) {
        if (orderExternalIds == null || orderExternalIds.isEmpty()) {
            clearOperation(operationId);
            return;
        }
        
        if (String.isNotBlank(registrationStatus)) {
            CSISIntegrationModels.setRegistrationStatus(registrationStatus);
        }
        
        String currentOrderId = orderExternalIds[0];
        List<String> remainingIds = new List<String>();
        
        if (orderExternalIds.size() > 1) {
            for (Integer i = 1; i < orderExternalIds.size(); i++) {
                remainingIds.add(orderExternalIds[i]);
            }
        }
        
        Set<Id> affectedEventIds = new Set<Id>();
        
        try {
            
            affectedEventIds = getAffectedEventIds(currentOrderId);
                         
            Boolean success = CSISIntegration.sendOrderToCsis(currentOrderId, specificAttendeeId);
            
            if (success) {
                
                if (!affectedEventIds.isEmpty()) {
                    updateEventCountsPostProcess(affectedEventIds);
                }
            } 
            // else {
            //     System.debug(LoggingLevel.ERROR, 'Failed to process order: ' + currentOrderId);
            // }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Error processing order: ' + currentOrderId + ' - ' + ex.getMessage());
        }
        
        if (!remainingIds.isEmpty()) {
            CSISOrderQueueable nextBatch = new CSISOrderQueueable(remainingIds, registrationStatus);
            nextBatch.specificAttendeeId = this.specificAttendeeId;
            chainQueueable(nextBatch);
        }
        
        clearOperation(operationId);
        CSISIntegrationManager.setLineItemProcessing(false);
        CSISIntegrationManager.setSkipParentTrigger(false);
    }
    
    @TestVisible
    private Set<Id> getAffectedEventIds(String orderExternalId) {
        Set<Id> eventIds = new Set<Id>();
        
        try {
            List<bt_stripe__Sales_Document__c> orderDocs = [
                SELECT Id, conference360__Event__c
                FROM bt_stripe__Sales_Document__c 
                WHERE externalId__c = :orderExternalId
                LIMIT 1
            ];
            
            if (!orderDocs.isEmpty() && orderDocs[0].conference360__Event__c != null) {
                eventIds.add(orderDocs[0].conference360__Event__c);
            }
            
            List<conference360__Attendee__c> attendees = [
                SELECT conference360__Event__c
                FROM conference360__Attendee__c
                WHERE conference360__Sales_Document__c IN (
                    SELECT Id FROM bt_stripe__Sales_Document__c WHERE externalId__c = :orderExternalId
                )
                AND conference360__Event__c != null
            ];
            
            for (conference360__Attendee__c attendee : attendees) {
                eventIds.add(attendee.conference360__Event__c);
            }
            
            
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Error getting affected event IDs: ' + ex.getMessage());
        }
        
        return eventIds;
    }
    
    @TestVisible
    private void updateEventCountsPostProcess(Set<Id> eventIds) {
        try {
            CSISIntegrationManager.setSkipParentTrigger(false);
            CSISIntegrationManager.setLineItemProcessing(false);
            List<conference360__Event__c> updatedEvents = getUpdatedEvents(eventIds);
            
            if (!updatedEvents.isEmpty()) {
                sendEventDataUpdatesToCsis(updatedEvents);
            }
            // else {
            //     System.debug('POST-PROCESS: No events found for CSIS integration');
            // }
            
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Error in post-process event updates: ' + ex.getMessage());
        } finally {
            CSISIntegrationManager.setAllowEventCountUpdates(false);
            CSISIntegrationManager.setSkipParentTrigger(false);
            CSISIntegrationManager.setLineItemProcessing(false);
        }
    }
    
    @TestVisible
    private List<conference360__Event__c> getUpdatedEvents(Set<Id> eventIds) {
        List<conference360__Event__c> events = [
            SELECT Id, conference360__Registered__c, conference360__Waitlisted__c,
                   Approved_to_Send_to_CSIS__c, Name, Event_ID__c
            FROM conference360__Event__c
            WHERE Id IN :eventIds
            AND Approved_to_Send_to_CSIS__c = true
        ];
        // for (conference360__Event__c event : events) {
        //     System.debug('POST-PROCESS: Event ' + event.Name + ' (ID: ' + event.Event_ID__c + 
        //                 ') - Registered: ' + event.conference360__Registered__c + 
        //                 ', Waitlisted: ' + event.conference360__Waitlisted__c);
        // }
        
        return events;
    }
    
    @TestVisible
    private void sendEventDataUpdatesToCsis(List<conference360__Event__c> events) {
        try {
            if (!events.isEmpty()) {
                CSISIntegration.sendEventDataOnly(events);
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Error sending event updates to CSIS: ' + ex.getMessage());
        }
    }
}