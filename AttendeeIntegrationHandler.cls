public class AttendeeIntegrationHandler {
    private static Boolean isExecuting = false;
    private static Set<Id> processedSubstitutions = new Set<Id>();

    public static void handleAfterInsert(List<conference360__Attendee__c> newAttendees) {
        if (isExecuting) return;
        isExecuting = true;

        try {
            CSISIntegrationManager.setSkipAttendeeTrigger(true);
            CSISIntegrationManager.setLineItemProcessing(true);
            CSISIntegrationModels.setRegistrationStatus(null);
            CSISIntegrationManager.resetState();

            updateRelatedLineItemsForNewAttendees(newAttendees);

            List<Id> attendeeIds = new List<Id>();
            List<conference360__Attendee__c> substitutionAttendees = new List<conference360__Attendee__c>();
            
            for (conference360__Attendee__c att : newAttendees) {
                attendeeIds.add(att.Id);
                
                if (att.Transfer_From_Attendee__c != null) {
                    substitutionAttendees.add(att);
                }
            }

            if (!substitutionAttendees.isEmpty()) {
                handleFlowSubstitutionAttendees(substitutionAttendees);
            }

            List<Id> regularAttendeeIds = new List<Id>();
            for (conference360__Attendee__c att : newAttendees) {
                if (att.Transfer_From_Attendee__c == null) {
                    regularAttendeeIds.add(att.Id);
                }
            }

            if (!regularAttendeeIds.isEmpty() && !Test.isRunningTest()) {
                Map<String, Object> params = new Map<String, Object>{
                    'attendeeIds' => regularAttendeeIds
                };
                CSISScheduledQueueable.scheduleQueueableJob('CSISAttendeeQueueable', params, 1);
            } else if (Test.isRunningTest() && !regularAttendeeIds.isEmpty()) {
                CSISUtility.sendSpecificAttendees(regularAttendeeIds);
            }
            
        } finally {
            CSISIntegrationModels.setRegistrationStatus(null);
            CSISIntegrationManager.resetState();
            CSISIntegrationManager.setLineItemProcessing(false);
            isExecuting = false;
        }
    }

    private static void updateRelatedLineItemsForNewAttendees(List<conference360__Attendee__c> newAttendees) {
        Set<Id> attendeeIds = new Set<Id>();
        Map<Id, String> attendeeStatusMap = new Map<Id, String>();
        
        for (conference360__Attendee__c attendee : newAttendees) {
            attendeeIds.add(attendee.Id);
            attendeeStatusMap.put(attendee.Id, attendee.conference360__Registration_Status__c);
        }
        
        List<bt_stripe__Line_Item__c> lineItemsToUpdate = new List<bt_stripe__Line_Item__c>();
        
        for (bt_stripe__Line_Item__c lineItem : [SELECT Id, conference360__Attendee__c, line_item_status__c 
                                      FROM bt_stripe__Line_Item__c 
                                      WHERE conference360__Attendee__c IN :attendeeIds]) {
            
            String attendeeStatus = attendeeStatusMap.get(lineItem.conference360__Attendee__c);
            String newLineItemStatus;
            
            if (attendeeStatus != null && attendeeStatus.contains('Cancel')) {
                newLineItemStatus = 'Canceled';
            } else if (attendeeStatus == 'Registered') {
                newLineItemStatus = 'Active';
            }
            
            if (lineItem.line_item_status__c != newLineItemStatus) {
                lineItem.line_item_status__c = newLineItemStatus;
                lineItemsToUpdate.add(lineItem);
            }
        }
        
        if (!lineItemsToUpdate.isEmpty()) {
            try {
                update lineItemsToUpdate;
            } catch (Exception e) {
                System.debug('Error updating line items: ' + e.getMessage());
            }
        }
    }
    
    public static void handleAfterUpdate(List<conference360__Attendee__c> newAttendees, 
                                     Map<Id, conference360__Attendee__c> oldMap) {
        if (isExecuting) return; 
        isExecuting = true;

        try {
            CSISIntegrationManager.setLineItemProcessing(true);
            
            updateRelatedLineItemsForUpdatedAttendees(newAttendees, oldMap);
            
            List<conference360__Attendee__c> attendeesWithStatusChange = new List<conference360__Attendee__c>();
            List<conference360__Attendee__c> cancelledSubstituteAttendees = new List<conference360__Attendee__c>();
            List<conference360__Attendee__c> attendeesWithRelevantChanges = new List<conference360__Attendee__c>();
            Set<Id> processedAttendeeIds = new Set<Id>(); 

            for (conference360__Attendee__c newAttendee : newAttendees) {
                conference360__Attendee__c oldAttendee = oldMap.get(newAttendee.Id);
                
                if (newAttendee.conference360__Registration_Status__c != oldAttendee.conference360__Registration_Status__c &&
                    newAttendee.conference360__Registration_Status__c == 'Cancelled - Substitute') {
                    cancelledSubstituteAttendees.add(newAttendee);
                    attendeesWithStatusChange.add(newAttendee);
                    processedAttendeeIds.add(newAttendee.Id);
                } else if (newAttendee.conference360__Registration_Status__c != oldAttendee.conference360__Registration_Status__c) {
                    attendeesWithStatusChange.add(newAttendee);
                    processedAttendeeIds.add(newAttendee.Id);
                }
                
                if (!processedAttendeeIds.contains(newAttendee.Id) && hasRelevantChanges(newAttendee, oldAttendee)) {
                    attendeesWithRelevantChanges.add(newAttendee);
                }
            }
            
            if (!cancelledSubstituteAttendees.isEmpty()) {
                handleFlowCancelledSubstituteAttendees(cancelledSubstituteAttendees);
            }

            if (!attendeesWithStatusChange.isEmpty()) {
                markOrdersForLineItemProcessing(attendeesWithStatusChange);
            }
            
            if (!attendeesWithRelevantChanges.isEmpty()) {
                List<Id> attendeeIdsToSync = new List<Id>();
                for (conference360__Attendee__c attendee : attendeesWithRelevantChanges) {
                    attendeeIdsToSync.add(attendee.Id);
                }
                
                if (!Test.isRunningTest()) {
                    Map<String, Object> params = new Map<String, Object>{
                        'attendeeIds' => attendeeIdsToSync
                    };
                    CSISScheduledQueueable.scheduleQueueableJob('CSISAttendeeQueueable', params, 1);
                } else {
                    CSISUtility.sendSpecificAttendees(attendeeIdsToSync);
                }
            }
            
            // if (!attendeesWithStatusChange.isEmpty()) {
            //     List<Id> statusChangeAttendeeIds = new List<Id>();
            //     for (conference360__Attendee__c attendee : attendeesWithStatusChange) {
            //         statusChangeAttendeeIds.add(attendee.Id);
            //     }
                
            //     if (!Test.isRunningTest()) {
            //         Map<String, Object> params = new Map<String, Object>{
            //             'attendeeIds' => statusChangeAttendeeIds
            //         };
            //         // CSISScheduledQueueable.scheduleQueueableJob('CSISAttendeeQueueable', params, 1);
            //     } else {
            //         CSISUtility.sendSpecificAttendees(statusChangeAttendeeIds);
            //     }
            // }
            
        } finally {
            CSISIntegrationManager.setLineItemProcessing(false);
            isExecuting = false;
        }
    }

    private static void updateRelatedLineItemsForUpdatedAttendees(List<conference360__Attendee__c> newAttendees, 
                                                                Map<Id, conference360__Attendee__c> oldMap) {
        Set<Id> attendeeIdsToProcess = new Set<Id>();
        
        for (conference360__Attendee__c attendee : newAttendees) {
            if (oldMap == null || 
                attendee.conference360__Registration_Status__c != oldMap.get(attendee.Id).conference360__Registration_Status__c) {
                attendeeIdsToProcess.add(attendee.Id);
            }
        }
        
        if (attendeeIdsToProcess.isEmpty()) {
            return;
        }
        
        Map<Id, String> attendeeStatusMap = new Map<Id, String>();
        for (conference360__Attendee__c attendee : newAttendees) {
            if (attendeeIdsToProcess.contains(attendee.Id)) {
                attendeeStatusMap.put(attendee.Id, attendee.conference360__Registration_Status__c);
            }
        }
        
        List<bt_stripe__Line_Item__c> lineItemsToUpdate = new List<bt_stripe__Line_Item__c>();
        
        for (bt_stripe__Line_Item__c lineItem : [SELECT Id, conference360__Attendee__c, Line_Item_Status__c 
                                      FROM bt_stripe__Line_Item__c 
                                      WHERE conference360__Attendee__c IN :attendeeIdsToProcess]) {
            
            String attendeeStatus = attendeeStatusMap.get(lineItem.conference360__Attendee__c);
            String newLineItemStatus;
            
            if (attendeeStatus != null && attendeeStatus.contains('Cancel')) {
                newLineItemStatus = 'Canceled';
            } else if (attendeeStatus == 'Registered') {
                newLineItemStatus = 'Active';
            }
            
            if (String.isNotBlank(newLineItemStatus) && lineItem.Line_Item_Status__c != newLineItemStatus) {
                lineItem.Line_Item_Status__c = newLineItemStatus;
                lineItemsToUpdate.add(lineItem);
            }
        }
        
        if (!lineItemsToUpdate.isEmpty()) {
            try {
                update lineItemsToUpdate;
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'LINE ITEM UPDATE ERROR: ' + e.getMessage());
            }
        }
    }

    @TestVisible
    private static void markOrdersForLineItemProcessing(List<conference360__Attendee__c> attendees) {
        CSISIntegrationManager.setLineItemProcessing(true);
        CSISIntegrationManager.setSkipParentTrigger(true);

        List<Id> attendeeIds = new List<Id>();
        for (conference360__Attendee__c attendee : attendees) {
            attendeeIds.add(attendee.Id);
        }

        Set<Id> documentIds = new Set<Id>();

        for (conference360__Attendee__c att : [
            SELECT conference360__Sales_Document__c 
            FROM conference360__Attendee__c 
            WHERE Id IN :attendeeIds AND conference360__Sales_Document__c != null
        ]) {
            documentIds.add(att.conference360__Sales_Document__c);
        }

        for (bt_stripe__Line_Item__c li : [
            SELECT bt_stripe__Sales_Document__c 
            FROM bt_stripe__Line_Item__c 
            WHERE conference360__Attendee__c IN :attendeeIds AND bt_stripe__Sales_Document__c != null
        ]) {
            documentIds.add(li.bt_stripe__Sales_Document__c);
        }

        for (Id docId : documentIds) {
            OrderTriggerHandler.processedOrderIds.add(docId);
            SalesDocumentTriggerHandler.processedDocIds.add(docId);
        }
    }

    @TestVisible
    private static Boolean hasRelevantChanges(conference360__Attendee__c newAttendee, conference360__Attendee__c oldAttendee) {
        return newAttendee.conference360__First_Name2__c != oldAttendee.conference360__First_Name2__c ||
               newAttendee.conference360__Last_Name2__c != oldAttendee.conference360__Last_Name2__c ||
               newAttendee.conference360__Title__c != oldAttendee.conference360__Title__c ||
               newAttendee.conference360__Street__c != oldAttendee.conference360__Street__c ||
               newAttendee.conference360__City__c != oldAttendee.conference360__City__c ||
               newAttendee.conference360__State__c != oldAttendee.conference360__State__c ||
               newAttendee.conference360__Postal_Code__c != oldAttendee.conference360__Postal_Code__c ||
               newAttendee.conference360__Country__c != oldAttendee.conference360__Country__c ||
               newAttendee.conference360__Email__c != oldAttendee.conference360__Email__c ||
               newAttendee.conference360__Phone2__c != oldAttendee.conference360__Phone2__c ||
               newAttendee.Computed_Id__c != oldAttendee.Computed_Id__c ||
               newAttendee.conference360__Account__c != oldAttendee.conference360__Account__c ||
               newAttendee.conference360__Event__c != oldAttendee.conference360__Event__c ||
               newAttendee.conference360__Event_Item__c != oldAttendee.conference360__Event_Item__c ||
               newAttendee.conference360__Sales_Document__c != oldAttendee.conference360__Sales_Document__c ||
               newAttendee.How_Heard_About_Event__c != oldAttendee.How_Heard_About_Event__c ||
               newAttendee.Special_Requests__c != oldAttendee.Special_Requests__c ||
               newAttendee.Name_on_roster_if_supplied_at_event__c != oldAttendee.Name_on_roster_if_supplied_at_event__c ||
               newAttendee.Company_Organization__c != oldAttendee.Company_Organization__c;
    }
    
    @TestVisible
    private static void handleFlowSubstitutionAttendees(List<conference360__Attendee__c> substitutionAttendees) {
        Map<Id, conference360__Attendee__c> attendeeMap = new Map<Id, conference360__Attendee__c>([
            SELECT Id, Transfer_From_Attendee__c, conference360__Event__c, 
                   conference360__Registration_Status__c, conference360__Sales_Document__c,
                   conference360__First_Name2__c, conference360__Last_Name2__c,
                   How_Heard_About_Event__c, Special_Requests__c, Name_on_roster_if_supplied_at_event__c
            FROM conference360__Attendee__c 
            WHERE Id IN :substitutionAttendees
        ]);

        for (conference360__Attendee__c newAttendee : attendeeMap.values()) {
            if (newAttendee.Transfer_From_Attendee__c != null && 
                !processedSubstitutions.contains(newAttendee.Id)) {
                
                processedSubstitutions.add(newAttendee.Id);
                triggerOrderCalloutForSubstitution(newAttendee);
            }
        }
    }

    @TestVisible
    private static void handleFlowCancelledSubstituteAttendees(List<conference360__Attendee__c> cancelledAttendees) {
        for (conference360__Attendee__c cancelledAttendee : cancelledAttendees) {
            triggerOrderCalloutForCancellation(cancelledAttendee);
        }
    }

    @TestVisible
    private static void triggerOrderCalloutForSubstitution(conference360__Attendee__c newAttendee) {
        try {
            List<bt_stripe__Line_Item__c> lineItems = [
                SELECT bt_stripe__Sales_Document__c, bt_stripe__Sales_Document__r.externalId__c
                FROM bt_stripe__Line_Item__c 
                WHERE conference360__Attendee__c = :newAttendee.Id
                LIMIT 1
            ];
            
            String orderExternalId = null;
            if (!lineItems.isEmpty() && lineItems[0].bt_stripe__Sales_Document__r.externalId__c != null) {
                orderExternalId = lineItems[0].bt_stripe__Sales_Document__r.externalId__c;
            } else if (newAttendee.conference360__Sales_Document__c != null) {
                List<bt_stripe__Sales_Document__c> docs = [
                    SELECT externalId__c 
                    FROM bt_stripe__Sales_Document__c 
                    WHERE Id = :newAttendee.conference360__Sales_Document__c
                    LIMIT 1
                ];
                if (!docs.isEmpty()) {
                    orderExternalId = docs[0].externalId__c;
                }
            }
            
            if (String.isNotBlank(orderExternalId)) {
                if (!Test.isRunningTest()) {
                    Map<String, Object> params = new Map<String, Object>{
                        'orderExternalId' => orderExternalId,
                        'isSubstitution' => true,
                        'triggerType' => 'FLOW_NEW_SUBSTITUTE'
                    };
                    CSISScheduledQueueable.scheduleQueueableJob('CSISOrderQueueable', params, 9); 
                } else {
                    CSISIntegration.sendOrderToCsis(orderExternalId);
                }
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'FLOW SUBSTITUTION: Error triggering order callout: ' + ex.getMessage());
        }
    }

    @TestVisible
    private static void triggerOrderCalloutForCancellation(conference360__Attendee__c cancelledAttendee) {
        try {
            String orderExternalId = null;
            
            if (cancelledAttendee.conference360__Sales_Document__c != null) {
                List<bt_stripe__Sales_Document__c> docs = [
                    SELECT externalId__c 
                    FROM bt_stripe__Sales_Document__c 
                    WHERE Id = :cancelledAttendee.conference360__Sales_Document__c
                    LIMIT 1
                ];
                if (!docs.isEmpty()) {
                    orderExternalId = docs[0].externalId__c;
                }
            } else {
                List<bt_stripe__Line_Item__c> lineItems = [
                    SELECT bt_stripe__Sales_Document__c, bt_stripe__Sales_Document__r.externalId__c
                    FROM bt_stripe__Line_Item__c 
                    WHERE conference360__Attendee__c = :cancelledAttendee.Id
                    LIMIT 1
                ];
                
                if (!lineItems.isEmpty() && lineItems[0].bt_stripe__Sales_Document__r.externalId__c != null) {
                    orderExternalId = lineItems[0].bt_stripe__Sales_Document__r.externalId__c;
                }
            }
            
            if (String.isNotBlank(orderExternalId)) {
                if (!Test.isRunningTest()) {
                    Map<String, Object> params = new Map<String, Object>{
                        'orderExternalId' => orderExternalId,
                        'attendeeId' => cancelledAttendee.Id,
                        'registrationStatus' => 'Cancelled - Substitute',
                        'triggerType' => 'FLOW_CANCEL_SUBSTITUTE'
                    };
                    CSISScheduledQueueable.scheduleQueueableJob('CSISOrderQueueable', params, 7);
                } else {
                    CSISIntegration.sendOrderToCsis(orderExternalId, cancelledAttendee.Id);
                }
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'FLOW CANCELLATION: Error triggering order callout: ' + ex.getMessage());
        }
    }
}