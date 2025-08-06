public class EventTriggerHandler {
    
    public static void handleAfterInsert(List<conference360__Event__c> newEvents) {
        if (CSISIntegrationManager.shouldSkipParentTrigger() && 
            !CSISIntegrationManager.isEventCountUpdateAllowed()) {
            return;
        }
        
        List<conference360__Event__c> eventsToProcess = new List<conference360__Event__c>();
        for (conference360__Event__c event : newEvents) {
            if (event.Approved_to_Send_to_CSIS__c == true) {
                eventsToProcess.add(event);
            }
        }
        if (!eventsToProcess.isEmpty()) {
            processCSISIntegration(eventsToProcess);
        }
    }
    
    public static void handleAfterUpdate(List<conference360__Event__c> newEvents, Map<Id, conference360__Event__c> oldMap) {
        System.debug('=== EVENT TRIGGER DEBUG START ===');
        System.debug('shouldSkipParentTrigger: ' + CSISIntegrationManager.shouldSkipParentTrigger());
        System.debug('isEventCountUpdateAllowed: ' + CSISIntegrationManager.isEventCountUpdateAllowed());
        System.debug('isLineItemProcessing: ' + CSISIntegrationManager.isLineItemProcessing());
        
        if (CSISIntegrationManager.shouldSkipParentTrigger() && 
            !CSISIntegrationManager.isEventCountUpdateAllowed()) {
            System.debug('EXITING: Skip conditions active');
            return;
        }
        
        List<conference360__Event__c> eventsToProcess = new List<conference360__Event__c>();
        
        for (conference360__Event__c event : newEvents) {
            System.debug('--- Processing Event: ' + event.Id + ' ---');
            System.debug('Event Approved to Send: ' + event.Approved_to_Send_to_CSIS__c);
            
            if (event.Approved_to_Send_to_CSIS__c == true) {
                conference360__Event__c oldEvent = oldMap.get(event.Id);

                System.debug('EVENT COUNT DEBUG - Event: ' + event.Id);
                System.debug('Old Registered: ' + oldEvent.conference360__Registered__c + ', New Registered: ' + event.conference360__Registered__c);
                System.debug('Old Waitlisted: ' + oldEvent.conference360__Waitlisted__c + ', New Waitlisted: ' + event.conference360__Waitlisted__c);
                System.debug('isLineItemProcessing: ' + CSISIntegrationManager.isLineItemProcessing());

                Boolean hasChanges = hasRelevantFieldChanged(event, oldEvent);
                Boolean isCountOnlyChange = isOnlyCountChange(event, oldEvent);
                Boolean isAttendeeProcessingActive = CSISIntegrationManager.isLineItemProcessing();
                
                System.debug('hasChanges: ' + hasChanges);
                System.debug('isCountOnlyChange: ' + isCountOnlyChange);
                System.debug('isAttendeeProcessingActive: ' + isAttendeeProcessingActive);
                
                if (hasChanges && isCountOnlyChange && isAttendeeProcessingActive) {
                    System.debug('ADDING EVENT: Count-only change during attendee processing');
                    eventsToProcess.add(event);
                    continue;
                }
                
                if (hasChanges) {
                    System.debug('ADDING EVENT: Has relevant changes');
                    eventsToProcess.add(event);
                } else {
                    System.debug('SKIPPING EVENT: No relevant changes detected');
                }
            } else {
                System.debug('SKIPPING EVENT: Not approved to send to CSIS');
            }
        }
        
        System.debug('Events to process count: ' + eventsToProcess.size());
        
        if (!eventsToProcess.isEmpty()) {
            System.debug('CALLING processCSISIntegration with ' + eventsToProcess.size() + ' events');
            processCSISIntegration(eventsToProcess);
        } else {
            System.debug('NO EVENTS TO PROCESS');
        }
        
        System.debug('=== EVENT TRIGGER DEBUG END ===');
    }
    
    private static Boolean isOnlyCountChange(conference360__Event__c newEvent, conference360__Event__c oldEvent) {
        Boolean countChanged = (newEvent.conference360__Registered__c != oldEvent.conference360__Registered__c ||
                               newEvent.conference360__Waitlisted__c != oldEvent.conference360__Waitlisted__c);
        
        Boolean otherFieldsChanged = (
            newEvent.Name != oldEvent.Name ||
            newEvent.conference360__Event_Start_Date__c != oldEvent.conference360__Event_Start_Date__c ||
            newEvent.conference360__Event_End_Date__c != oldEvent.conference360__Event_End_Date__c ||
            newEvent.conference360__Status__c != oldEvent.conference360__Status__c ||
            newEvent.L3__c != oldEvent.L3__c ||
            newEvent.Custom_Event_Page_URL__c != oldEvent.Custom_Event_Page_URL__c ||
            newEvent.conference360__Organizer_Account__c != oldEvent.conference360__Organizer_Account__c ||
            newEvent.Fiscal_Year__c != oldEvent.Fiscal_Year__c ||
            newEvent.Event_ID__c != oldEvent.Event_ID__c ||
            (newEvent.Approved_to_Send_to_CSIS__c == true && oldEvent.Approved_to_Send_to_CSIS__c == false)
        );
        
        System.debug('COUNT CHANGE DEBUG:');
        System.debug('countChanged: ' + countChanged);
        System.debug('otherFieldsChanged: ' + otherFieldsChanged);
        System.debug('Result (countChanged && !otherFieldsChanged): ' + (countChanged && !otherFieldsChanged));
        
        return countChanged && !otherFieldsChanged;
    }
    
    private static Boolean hasRelevantFieldChanged(conference360__Event__c newEvent, conference360__Event__c oldEvent) {
        Boolean result = (
            newEvent.Name != oldEvent.Name ||
            newEvent.conference360__Event_Start_Date__c != oldEvent.conference360__Event_Start_Date__c ||
            newEvent.conference360__Event_End_Date__c != oldEvent.conference360__Event_End_Date__c ||
            newEvent.conference360__Status__c != oldEvent.conference360__Status__c ||
            newEvent.L3__c != oldEvent.L3__c ||
            newEvent.Custom_Event_Page_URL__c != oldEvent.Custom_Event_Page_URL__c ||
            newEvent.conference360__Organizer_Account__c != oldEvent.conference360__Organizer_Account__c ||
            newEvent.Fiscal_Year__c != oldEvent.Fiscal_Year__c ||
            newEvent.Event_ID__c != oldEvent.Event_ID__c ||
            newEvent.conference360__Registered__c != oldEvent.conference360__Registered__c ||
            newEvent.conference360__Waitlisted__c != oldEvent.conference360__Waitlisted__c ||
            (newEvent.Approved_to_Send_to_CSIS__c == true && oldEvent.Approved_to_Send_to_CSIS__c == false)
        );
        
        System.debug('RELEVANT FIELD CHANGE DEBUG: ' + result);
        return result;
    }
    
    private static void processCSISIntegration(List<conference360__Event__c> events) {
        System.debug('=== processCSISIntegration DEBUG ===');
        System.debug('isFuture: ' + System.isFuture());
        System.debug('isQueueable: ' + System.isQueueable());
        System.debug('Events count: ' + events.size());
        
        if (Trigger.isExecuting || (!System.isFuture() && !System.isQueueable())) {
            System.debug('ENQUEUEING: CSISEventQueueable.enqueueEventsOnly');
            CSISEventQueueable.enqueueEventsOnly(getEventIds(events));
        } else {
            System.debug('CALLING: CSISIntegration.sendEventDataOnly');
            CSISIntegration.sendEventDataOnly(events);
        }
    }
    
    @TestVisible
    private static List<Id> getEventIds(List<conference360__Event__c> events) {
        List<Id> eventIds = new List<Id>();
        for (conference360__Event__c event : events) {
            eventIds.add(event.Id);
        }
        return eventIds;
    }
}