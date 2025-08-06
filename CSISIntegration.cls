public class CSISIntegration {
     
    public static Boolean sendEventsWithJWT(List<conference360__Event__c> events, Set<Id> specificAttendeeIds) {
        return sendEventsWithJWT(events, specificAttendeeIds, true);
    }
    
    public static Boolean sendEventsWithJWT(List<conference360__Event__c> events) {
        return sendEventsWithJWT(events, null, true); 
    }
    
    public static Boolean sendEventDataOnly(List<conference360__Event__c> events) {
        return sendEventsWithJWT(events, null, false);
    }
    
    public static Boolean sendEventsWithJWT(List<conference360__Event__c> events, Set<Id> specificAttendeeIds, Boolean includeRegistrants) {
        if (events == null || events.isEmpty()) {
            return false;
        }

        String operationKey = 'EVENT_INTEGRATION_' + String.join(new List<Id>(new Map<Id, conference360__Event__c>(events).keySet()), '_');
        if (specificAttendeeIds != null && !specificAttendeeIds.isEmpty()) {
            operationKey += '_ATTENDEES_' + String.join(new List<Id>(specificAttendeeIds), '_');
        }
        operationKey += '_INCLUDE_REG_' + includeRegistrants;
        
        if (CSISIntegrationManager.isOperationInProgress(operationKey)) {
            return true;
        }
        
        CSISIntegrationManager.startOperation(operationKey);

        try {
            if (Limits.getDMLStatements() > 0 ) {
                List<Id> eventIds = new List<Id>();
                List<Id> attendeeIds = new List<Id>();
                
                for (conference360__Event__c evt : events) {
                    eventIds.add(evt.Id);
                }
                
                if (specificAttendeeIds != null) {
                    attendeeIds.addAll(new List<Id>(specificAttendeeIds));
                }
                
                System.enqueueJob(new CSISEventQueueable(events, specificAttendeeIds, includeRegistrants));
                return true; 
            }

            if (CSISIntegrationManager.isLineItemProcessing() && includeRegistrants) {
                return true;
            }
            
            CSISIntegrationModels.setRegistrationStatus(null);
            
            Set<Id> eventIds = new Set<Id>();
            for (conference360__Event__c evt : events) {
                eventIds.add(evt.Id);
            }
            
            List<conference360__Event__c> fullEvents = [
                SELECT Id, Name, externalId__c, Department__r.ATP_Id__c, Fiscal_Year__c, Department__r.Computed_ID__c,
                       conference360__Event_Start_Date__c, conference360__Event_End_Date__c,
                       Course_Offering__r.SectionNumber, conference360__Status__c, L3__c, Event_ID__c,
                       Custom_Event_Page_URL__c, conference360__Organizer_Account__c,
                       conference360__Organizer_Account__r.Computed_ID__c,
                       conference360__Organizer_Account__r.Name,
                       conference360__Registered__c, conference360__Waitlisted__c
                FROM conference360__Event__c 
                WHERE Id IN :eventIds
            ];
            
            Map<Id, List<conference360__Attendee__c>> eventToAttendeesMap = new Map<Id, List<conference360__Attendee__c>>();
            
            if (includeRegistrants) {
                String attendeeQuery = 'SELECT Id, Computed_ID__c, conference360__Event__c, Transfer_From_Attendee__c, ' +
                         'conference360__First_Name2__c, conference360__Last_Name2__c, ' +
                         'conference360__Title__c, conference360__Street__c, conference360__City__c, ' +
                         'conference360__State__c, conference360__Postal_Code__c, conference360__Country__c, ' +
                         'conference360__Email2__c, conference360__Phone2__c, conference360__Registration_Status__c, ' +
                         'conference360__Contact__r.externalId__c, conference360__Contact__r.Fax, ' +
                         'conference360__Account__r.Name, conference360__Account__r.Computed_ID__c, ' +
                         'conference360__Event__r.Event_ID__c, conference360__Event__r.externalId__c, ' +
                         'conference360__Event__r.L3__c, conference360__Event_Item__r.conference360__Product__r.ProductCode, ' +
                         'conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c, ' +
                         'How_Heard_About_Event__c, Special_Requests__c, Name_on_roster_if_supplied_at_event__c, ' +
                         'Company_Organization__c , conference360__Sales_Document__c ' + 
                         'FROM conference360__Attendee__c ' +
                         'WHERE conference360__Event__c IN :eventIds';

                if (specificAttendeeIds != null && !specificAttendeeIds.isEmpty()) {
                    attendeeQuery += ' AND Id IN :specificAttendeeIds';
                }
                
                for (Id eventId : eventIds) {
                    eventToAttendeesMap.put(eventId, new List<conference360__Attendee__c>());
                }
                
                for (conference360__Attendee__c attendee : Database.query(attendeeQuery)) {
                    if (eventToAttendeesMap.containsKey(attendee.conference360__Event__c)) {
                        eventToAttendeesMap.get(attendee.conference360__Event__c).add(attendee);
                    }
                }
            }
            
            Boolean overallSuccess = true;
            List<conference360__Event__c> eventsToUpdate = new List<conference360__Event__c>();
            Datetime now = Datetime.now();
            
            for (conference360__Event__c event : fullEvents) {
                CSISIntegrationModels.CSISPayload payload = new CSISIntegrationModels.CSISPayload();
                
                CSISIntegrationModels.EventDataModel eventModel = new CSISIntegrationModels.EventDataModel(event);
                payload.data.eventData = eventModel;
                
                if (includeRegistrants) {
                    List<conference360__Attendee__c> attendees = eventToAttendeesMap.containsKey(event.Id) 
                        ? eventToAttendeesMap.get(event.Id) 
                        : new List<conference360__Attendee__c>();

                    payload.data.registrants = new List<CSISIntegrationModels.CsisRegistrant>();
                    
                    for (conference360__Attendee__c attendee : attendees) {
                        CSISIntegrationModels.CsisRegistrant registrantModel = new CSISIntegrationModels.CsisRegistrant(attendee);
                        payload.data.registrants.add(registrantModel);
                    }
                    payload.data.orderData = getOrderDataForAttendees(attendees, null);
                } else {
                    payload.data.registrants = null;
                    payload.data.orderData = null; 
                }
                
                String jsonBody = JSON.serialize(payload);
                System.debug('CSIS Event JSON Payload: ' + jsonBody);
                
                HttpRequest req = new HttpRequest();
                req.setEndpoint('callout:CSIS_Endpoint');
                req.setMethod('POST');
                req.setBody(jsonBody);
                req.setTimeout(120000);
                
                Http http = new Http();
                try {
                    HttpResponse res = http.send(req);
                    boolean success = res.getStatusCode() >= 200 && res.getStatusCode() < 300;
                    
                    if (success) {
                        eventsToUpdate.add(new conference360__Event__c(
                            Id = event.Id,
                            Event_Data_Sent_to_CSIS__c = true,
                            CSIS_Transmission_Timestamp__c = now
                        ));
                    } else {
                        overallSuccess = false;
                    }
                } catch(Exception ex) {
                    overallSuccess = false;
                }
            }
            
            if (!eventsToUpdate.isEmpty()) {
                CSISIntegrationManager.setSkipAttendeeTrigger(true);
                CSISIntegrationManager.setSkipParentTrigger(true);
                
                try {
                    update eventsToUpdate;
                } catch (Exception ex) {
                    // System.debug(LoggingLevel.ERROR, 'Error updating events: ' + ex.getMessage());
                } finally {
                    CSISIntegrationManager.setSkipAttendeeTrigger(false);
                    CSISIntegrationManager.setSkipParentTrigger(false);
                }
            }
            
            return overallSuccess;
            
        } finally {
            CSISIntegrationManager.endOperation(operationKey);
        }
    }
    
    public static Boolean sendOrderToCsis(String orderExternalId, Id specificAttendeeId) {
        if (String.isBlank(orderExternalId)) {
            return false;
        }

        if (Limits.getDMLStatements() > 0) {
            System.enqueueJob(new CSISOrderQueueable(orderExternalId, specificAttendeeId));
            return true;
        }

        CSISIntegrationModels.setRegistrationStatus(null);
        try {
            List<bt_stripe__Sales_Document__c> orderDocs = [
                SELECT Id, externalId__c, bt_stripe__Bill_To__c, Name,
                    bt_stripe__Bill_To__r.externalId__c, bt_stripe__Payment_Status__c, 
                    conference360__Event__c, conference360__Event__r.externalId__c, conference360__Event__r.Event_ID__c,
                    conference360__Event__r.conference360__Organizer_Account__r.Computed_ID__c,
                    bt_stripe__Total_Amount__c, bt_stripe__Balance_Paid_Amount__c, createdDate, 
                    bt_stripe__Balance_Due_Amount__c, LastModifiedDate, bt_stripe__Tax_Amount__c, 
                    conference360__Event__r.L3__c, bt_stripe__Bill_To__r.Computed_ID__c, bt_Stripe__Status__c
                FROM bt_stripe__Sales_Document__c 
                WHERE externalId__c = :orderExternalId
                LIMIT 1
            ];
            
            if (orderDocs.isEmpty()) {
                return false;
            }
            
            bt_stripe__Sales_Document__c orderDoc = orderDocs[0];
            
            SubstitutionChainResult chainResult = buildCompleteSubstitutionChain(orderDoc, specificAttendeeId);
            
            return sendOrderAndRegistrantsToCSIS(orderDoc, chainResult.allOrderLineItems, chainResult.allAttendees, chainResult.primaryAttendee);
            
        } catch (Exception ex) {
            return false;
        }
    }

    public static Boolean sendOrderToCsis(String orderExternalId) {
        return sendOrderToCsis(orderExternalId, null);
    }
    
    @TestVisible
    private static SubstitutionChainResult buildCompleteSubstitutionChain(bt_stripe__Sales_Document__c orderDoc, Id specificAttendeeId) {
        SubstitutionChainResult result = new SubstitutionChainResult();
        
        Set<Id> allAttendeeIds = new Set<Id>();
        Set<Id> currentActiveAttendeeIds = new Set<Id>();
        
        // ALWAYS get ALL line items for this order
        List<bt_stripe__Line_Item__c> allOrderLineItems = [
            SELECT Id, bt_stripe__Sales_Document__c, bt_stripe__Sort_Order__c, conference360__Attendee__c,
                conference360__Attendee__r.conference360__Account__r.Computed_ID__c,
                bt_stripe__Description__c, bt_stripe__Quantity__c, bt_stripe__List_Price__c, 
                bt_stripe__Tax_Amount__c, bt_stripe__Item_Name__c, Line_Item_Status__c,
                bt_stripe__Product__c, bt_stripe__Product__r.ProductCode, bt_stripe__Product__r.Product_Code_Base__c, 
                bt_stripe__Sales_Document__r.Name, bt_stripe__Sales_Document__r.externalId__c, 
                CreatedDate, LastModifiedDate, conference360__Event_Item__r.conference360__Product__c, 
                conference360__Event_Item__r.conference360__Product__r.ProductCode, 
                conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c
            FROM bt_stripe__Line_Item__c 
            WHERE bt_stripe__Sales_Document__c = :orderDoc.Id
        ];
        
        // Store ALL line items from the order in the result
        result.allOrderLineItems = allOrderLineItems;
        
        // Get attendees from ALL line items in the order
        for (bt_stripe__Line_Item__c item : allOrderLineItems) {
            if (item.conference360__Attendee__c != null) {
                currentActiveAttendeeIds.add(item.conference360__Attendee__c);
                allAttendeeIds.add(item.conference360__Attendee__c);
            }
        }
        
        // ALWAYS get ALL attendees on this sales document
        List<conference360__Attendee__c> salesDocAttendees = [
            SELECT Id, conference360__Registration_Status__c
            FROM conference360__Attendee__c 
            WHERE conference360__Sales_Document__c = :orderDoc.Id
        ];
        
        System.debug('ATTENDEE DEBUG: Found ' + salesDocAttendees.size() + ' attendees on sales document ' + orderDoc.Id);
        
        for (conference360__Attendee__c att : salesDocAttendees) {
            // Include ALL attendees, not just non-cancelled ones
            allAttendeeIds.add(att.Id);
            System.debug('ATTENDEE DEBUG: Adding attendee ' + att.Id + ' with status ' + att.conference360__Registration_Status__c);
        }
        
        System.debug('ATTENDEE DEBUG: Total unique attendee IDs: ' + allAttendeeIds.size());
        
        if (!allAttendeeIds.isEmpty()) {
            result.allAttendees = [
                SELECT Id, Computed_ID__c, conference360__Event__c, conference360__Sales_Document__c,
                    Transfer_From_Attendee__c, conference360__Registration_Status__c,
                    conference360__First_Name2__c, conference360__Last_Name2__c, 
                    conference360__Title__c, conference360__Street__c, conference360__City__c,
                    conference360__State__c, conference360__Postal_Code__c, conference360__Country__c,
                    conference360__Email2__c, conference360__Phone2__c,
                    conference360__Contact__r.externalId__c, conference360__Contact__r.Fax,
                    conference360__Account__r.Name, conference360__Account__r.Computed_ID__c,
                    conference360__Event__r.externalId__c, conference360__Event__r.L3__c, 
                    conference360__Event__r.Event_ID__c,
                    conference360__Event_Item__r.conference360__Product__r.ProductCode,
                    conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c,
                    How_Heard_About_Event__c, Special_Requests__c, Name_on_roster_if_supplied_at_event__c,
                    conference360__Account__c, Company_Organization__c
                FROM conference360__Attendee__c
                WHERE Id IN :allAttendeeIds
                ORDER BY CreatedDate ASC
            ];
            
            System.debug('ATTENDEE DEBUG: Retrieved ' + result.allAttendees.size() + ' full attendee records');
            for (conference360__Attendee__c att : result.allAttendees) {
                System.debug('ATTENDEE DEBUG: ' + att.conference360__First_Name2__c + ' ' + att.conference360__Last_Name2__c + ' (' + att.conference360__Registration_Status__c + ')');
            }
            
            // Set the primary attendee (the one that triggered the call if specified)
            if (specificAttendeeId != null) {
                for (conference360__Attendee__c att : result.allAttendees) {
                    if (att.Id == specificAttendeeId) {
                        result.primaryAttendee = att;
                        CSISIntegrationModels.setRegistrationStatus(att.conference360__Registration_Status__c);
                        System.debug('ATTENDEE DEBUG: Set primary attendee to ' + att.conference360__First_Name2__c + ' ' + att.conference360__Last_Name2__c);
                        break;
                    }
                }
            } else {
                // Find a registered attendee to be primary
                for (conference360__Attendee__c att : result.allAttendees) {
                    if (currentActiveAttendeeIds.contains(att.Id) && att.conference360__Registration_Status__c == 'Registered') {
                        result.primaryAttendee = att;
                        System.debug('ATTENDEE DEBUG: Set primary attendee to registered ' + att.conference360__First_Name2__c + ' ' + att.conference360__Last_Name2__c);
                        break;
                    }
                }
                
                if (result.primaryAttendee == null && !result.allAttendees.isEmpty()) {
                    result.primaryAttendee = result.allAttendees[0];
                    System.debug('ATTENDEE DEBUG: Set primary attendee to first attendee ' + result.primaryAttendee.conference360__First_Name2__c + ' ' + result.primaryAttendee.conference360__Last_Name2__c);
                }
            }
            
            result.currentActiveAttendeeIds = currentActiveAttendeeIds;
            System.debug('ATTENDEE DEBUG: Current active attendee IDs: ' + currentActiveAttendeeIds);
        }
        
        // Fallback logic remains the same but with debug
        if (result.allAttendees.isEmpty() && orderDoc.conference360__Event__c != null && orderDoc.bt_stripe__Bill_To__c != null) {
            System.debug('ATTENDEE DEBUG: No attendees found on sales doc, trying fallback query by event and bill-to account');
            result.allAttendees = [
                SELECT Id, Computed_ID__c, conference360__Event__c, conference360__Sales_Document__c,
                    Transfer_From_Attendee__c, conference360__Registration_Status__c,
                    conference360__First_Name2__c, conference360__Last_Name2__c, 
                    conference360__Title__c, conference360__Street__c, conference360__City__c,
                    conference360__State__c, conference360__Postal_Code__c, conference360__Country__c,
                    conference360__Email2__c, conference360__Phone2__c,
                    conference360__Contact__r.externalId__c, conference360__Contact__r.Fax,
                    conference360__Account__r.Name, conference360__Account__r.Computed_ID__c,
                    conference360__Event__r.externalId__c, conference360__Event__r.L3__c, 
                    conference360__Event__r.Event_ID__c,
                    conference360__Event_Item__r.conference360__Product__r.ProductCode,
                    conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c,
                    How_Heard_About_Event__c, Special_Requests__c, Name_on_roster_if_supplied_at_event__c,
                    conference360__Account__c, Company_Organization__c
                FROM conference360__Attendee__c
                WHERE conference360__Event__c = :orderDoc.conference360__Event__c 
                AND conference360__Contact__r.AccountId = :orderDoc.bt_stripe__Bill_To__c
                AND conference360__Registration_Status__c != 'Cancelled - Substitute'
                LIMIT 50
            ];
            
            System.debug('ATTENDEE DEBUG: Fallback query found ' + result.allAttendees.size() + ' attendees');
            
            if (!result.allAttendees.isEmpty()) {
                result.primaryAttendee = result.allAttendees[0];
            }
        }
        
        return result;
    }

    @TestVisible
    private static Boolean sendOrderAndRegistrantsToCSIS(bt_stripe__Sales_Document__c orderDoc, 
                                                        List<bt_stripe__Line_Item__c> lineItems, 
                                                        List<conference360__Attendee__c> attendees, 
                                                        conference360__Attendee__c attendeeWithStatus) {
        CSISIntegrationModels.setRegistrationStatus(null);
        List<CSISIntegrationModels.CsisRegistrant> registrantModels = new List<CSISIntegrationModels.CsisRegistrant>();
        
        String registrationStatus = null;
        
        if (attendeeWithStatus != null) {
            registrationStatus = attendeeWithStatus.conference360__Registration_Status__c;
            CSISIntegrationModels.setRegistrationStatus(registrationStatus);
        }
        
        Set<Id> currentActiveAttendeeIds = new Set<Id>();
        for (bt_stripe__Line_Item__c item : lineItems) {
            if (item.conference360__Attendee__c != null) {
                currentActiveAttendeeIds.add(item.conference360__Attendee__c);
            }
        }
        
        for (conference360__Attendee__c attendee : attendees) {
            CSISIntegrationModels.CsisRegistrant registrantModel = new CSISIntegrationModels.CsisRegistrant(attendee);
            
            String regStatus = attendee.conference360__Registration_Status__c;

            if (regStatus == 'Cancelled - Substitute') {
                registrantModel.RegistrationStatus = 'X';
                            
            } else if (regStatus == 'Cancelled') {
                registrantModel.RegistrationStatus = 'X';
                            
            } else if (regStatus == 'Registered' && currentActiveAttendeeIds.contains(attendee.Id)) {
                registrantModel.RegistrationStatus = 'A';
                            
            } else if (regStatus == 'Registered') {
                registrantModel.RegistrationStatus = 'A';
                            
            } else {
                registrantModel.RegistrationStatus = 'X';
            }
            
            registrantModels.add(registrantModel);
        }
        
        CSISIntegrationModels.CsisOrderData orderModel = new CSISIntegrationModels.CsisOrderData(orderDoc);
        
        String originalBillingAccount = orderModel.OrderAccount;
        
        if (registrationStatus == 'Cancelled - Substitute') {
            orderModel.OrderStatus = 'A';
            
        } else if (registrationStatus == 'Cancelled') {
            orderModel.OrderStatus = 'X';
            
        } else if (registrationStatus == 'Registered') {
            orderModel.OrderStatus = 'A';
            
        } else {
            orderModel.OrderStatus = 'A';
        }
        
        if (isGroupOrderWithMixedStatuses(orderDoc.Id, attendeeWithStatus, registrationStatus)) {
            orderModel.OrderStatus = 'A';
        }
        
        
        List<bt_stripe__Line_Item__c> filteredLineItems = lineItems;

        Map<Id, conference360__Attendee__c> cancelledToReplacementMap = new Map<Id, conference360__Attendee__c>();

        for (conference360__Attendee__c att : attendees) {
            if (att.conference360__Registration_Status__c == 'Cancelled - Substitute') {
                for (conference360__Attendee__c replacement : attendees) {
                    if (replacement.Id != att.Id && 
                        replacement.conference360__Registration_Status__c == 'Registered' &&
                        currentActiveAttendeeIds.contains(replacement.Id)) {
                        cancelledToReplacementMap.put(att.Id, replacement);
                        break;
                    }
                }
            }
        }

        orderModel.OrderItems = new List<CSISIntegrationModels.OrderItem>();
        for (bt_stripe__Line_Item__c lineItem : filteredLineItems) {
            CSISIntegrationModels.OrderItem itemModel = new CSISIntegrationModels.OrderItem(lineItem);
            
            if (!cancelledToReplacementMap.isEmpty() && 
                cancelledToReplacementMap.containsKey(lineItem.conference360__Attendee__c)) {
                
                conference360__Attendee__c replacementAttendee = cancelledToReplacementMap.get(lineItem.conference360__Attendee__c);
                
                itemModel.RegistrationAccount = replacementAttendee.conference360__Account__r.Computed_ID__c;
                itemModel.ItemDescription = lineItem.bt_stripe__Item_Name__c;
                itemModel.ItemStatus = 'O';
                
                
            } else { 
                Id lineItemAttendeeId = lineItem.conference360__Attendee__c;
                for (conference360__Attendee__c att : attendees) {
                    if (att.Id == lineItemAttendeeId) {
                        if (att.conference360__Registration_Status__c == 'Cancelled') {
                            itemModel.ItemStatus = 'X';
                            
                        } else if (att.conference360__Registration_Status__c == 'Cancelled - Substitute') {
                            itemModel.ItemStatus = 'X';
                            
                        } else if (att.conference360__Registration_Status__c == 'Registered') {
                            itemModel.ItemStatus = 'O';
                            
                        } else {
                            itemModel.ItemStatus = 'X';
                        }
                        break;
                    }
                }
            }
            
            orderModel.OrderItems.add(itemModel);
        }
        
        CSISIntegrationModels.CSISPayload payload = new CSISIntegrationModels.CSISPayload();
        payload.data.orderData = orderModel;
        payload.data.registrants = registrantModels.isEmpty() ? null : registrantModels;
        String jsonBody = JSON.serialize(payload);
        System.debug('CSIS Order JSON Payload: ' + jsonBody);
        
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:CSIS_Endpoint');
        req.setMethod('POST');
        req.setBody(jsonBody);
        req.setTimeout(120000);
        
        Http http = new Http();
        try {
            HttpResponse res = http.send(req);
            System.debug('CSIS Order callout response: ' + res.getBody());
            
            boolean success = res.getStatusCode() >= 200 && res.getStatusCode() < 300;
            
            if (success) {
                if (!System.isFuture() && !System.isQueueable()) {
                    System.enqueueJob(new CSISUpdateOrderStatusRecordQueueable(orderDoc.Id));
                }
                
                if (registrationStatus != null && registrationStatus.contains('Cancel') && attendeeWithStatus != null) {
                    updateLineItemStatusForAttendee(orderDoc.Id, attendeeWithStatus.Id, 'Canceled');
                }
                
                return true;
            } else {
                return false;
            }
        } catch(Exception ex) {
            return false;
        }
    }

    @TestVisible
    private static Boolean isGroupOrderWithMixedStatuses(Id orderDocId, conference360__Attendee__c specificAttendee, String currentRegStatus) {
        if (specificAttendee == null || currentRegStatus == null || !currentRegStatus.contains('Cancel')) {
            return false;
        }
        
        List<conference360__Attendee__c> allOrderAttendees = [
            SELECT Id, conference360__Registration_Status__c
            FROM conference360__Attendee__c 
            WHERE conference360__Sales_Document__c = :orderDocId
        ];
        
        if (allOrderAttendees.isEmpty()) {
            allOrderAttendees = [
                SELECT Id, conference360__Registration_Status__c
                FROM conference360__Attendee__c 
                WHERE Id IN (
                    SELECT conference360__Attendee__c 
                    FROM bt_stripe__Line_Item__c 
                    WHERE bt_stripe__Sales_Document__c = :orderDocId
                    AND conference360__Attendee__c != null
                )
            ];
        }
        
        if (allOrderAttendees.size() <= 1) {
            return false;
        }
        
        for (conference360__Attendee__c attendee : allOrderAttendees) {
            if (attendee.Id == specificAttendee.Id) {
                continue;
            }
            
            if (attendee.conference360__Registration_Status__c == 'Registered' || 
                (attendee.conference360__Registration_Status__c != null && 
                 !attendee.conference360__Registration_Status__c.contains('Cancel'))) {
                return true;
            }
        }
        
        return false;
    }

    @TestVisible
    private static void updateLineItemStatusForAttendee(Id orderDocId, Id attendeeId, String status) {
        try {
            List<bt_stripe__Line_Item__c> itemsToUpdate = [
                SELECT Id, Line_Item_Status__c
                FROM bt_stripe__Line_Item__c
                WHERE bt_stripe__Sales_Document__c = :orderDocId
                AND conference360__Attendee__c = :attendeeId
            ];
            
            if (!itemsToUpdate.isEmpty()) {
                for (bt_stripe__Line_Item__c item : itemsToUpdate) {
                    item.Line_Item_Status__c = status;
                }
                
                update itemsToUpdate;
            }
        } catch (Exception ex) {
            // System.debug(LoggingLevel.ERROR, 'Error updating line item status: ' + ex.getMessage());
        }
    }
    
    @TestVisible
    private class SubstitutionChainResult {
        public List<conference360__Attendee__c> allAttendees { get; set; }
        public conference360__Attendee__c primaryAttendee { get; set; }
        public Set<Id> currentActiveAttendeeIds { get; set; }
        public List<bt_stripe__Line_Item__c> allOrderLineItems { get; set; }
        
        public SubstitutionChainResult() {
            this.allAttendees = new List<conference360__Attendee__c>();
            this.primaryAttendee = null;
            this.currentActiveAttendeeIds = new Set<Id>();
            this.allOrderLineItems = new List<bt_stripe__Line_Item__c>();
        }
    }
    
    public static Boolean sendAttendeesToCsis(List<Id> attendeeIds) {
        if (attendeeIds == null || attendeeIds.isEmpty()) {
            return false;
        }
        String operationKey = 'ATTENDEE_ONLY_INTEGRATION_' + String.join(attendeeIds, '_');
        
        if (CSISIntegrationManager.isOperationInProgress(operationKey)) {
            return true;
        }
        
        CSISIntegrationManager.startOperation(operationKey);

        try {
            if (Limits.getDMLStatements() > 0) {
                System.enqueueJob(new CSISAttendeeQueueable(attendeeIds));
                return true; 
            }

            CSISIntegrationModels.setRegistrationStatus(null);
            
            List<conference360__Attendee__c> attendees = [
                SELECT Id, Computed_ID__c, conference360__Event__c, Transfer_From_Attendee__c,
                       conference360__Registration_Status__c, conference360__First_Name2__c, 
                       conference360__Last_Name2__c, conference360__Title__c, conference360__Street__c, 
                       conference360__City__c, conference360__State__c, conference360__Postal_Code__c, 
                       conference360__Country__c, conference360__Email2__c, conference360__Phone2__c,
                       conference360__Contact__r.externalId__c, conference360__Contact__r.Fax,
                       conference360__Account__r.Name, conference360__Account__r.Computed_ID__c,
                       conference360__Event__r.Event_ID__c, conference360__Event__r.externalId__c,
                       conference360__Event__r.L3__c, conference360__Event_Item__r.conference360__Product__r.ProductCode,
                       conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c,
                       How_Heard_About_Event__c, Special_Requests__c, Name_on_roster_if_supplied_at_event__c,
                       Company_Organization__c, conference360__Sales_Document__c
                FROM conference360__Attendee__c
                WHERE Id IN :attendeeIds
            ];
            
            if (attendees.isEmpty()) {
                return false;
            }

            Map<Id, List<conference360__Attendee__c>> eventToAttendeesMap = new Map<Id, List<conference360__Attendee__c>>();
            
            for (conference360__Attendee__c attendee : attendees) {
                if (attendee.conference360__Event__c != null) {
                    if (!eventToAttendeesMap.containsKey(attendee.conference360__Event__c)) {
                        eventToAttendeesMap.put(attendee.conference360__Event__c, new List<conference360__Attendee__c>());
                    }
                    eventToAttendeesMap.get(attendee.conference360__Event__c).add(attendee);
                }
            }
            
            Boolean overallSuccess = true;
            
            return overallSuccess;
            
        } finally {
            CSISIntegrationManager.endOperation(operationKey);
        }
    }

    @TestVisible
    private static CSISIntegrationModels.CsisOrderData getOrderDataForAttendees(List<conference360__Attendee__c> attendees, Set<Id> specificAttendeeIds) {
        if (attendees == null || attendees.isEmpty()) {
            return null;
        }
        
        Set<Id> salesDocumentIds = new Set<Id>();
        for (conference360__Attendee__c attendee : attendees) {
            if (attendee.conference360__Sales_Document__c != null) {
                salesDocumentIds.add(attendee.conference360__Sales_Document__c);
            }
        }
        
        if (salesDocumentIds.isEmpty()) {
            return null;
        }
        
        List<bt_stripe__Sales_Document__c> orderDocs = [
            SELECT Id, externalId__c, bt_stripe__Bill_To__c, Name,
                bt_stripe__Bill_To__r.externalId__c, bt_stripe__Payment_Status__c, 
                conference360__Event__c, conference360__Event__r.externalId__c, conference360__Event__r.Event_ID__c,
                conference360__Event__r.conference360__Organizer_Account__r.Computed_ID__c,
                bt_stripe__Total_Amount__c, bt_stripe__Balance_Paid_Amount__c, createdDate, 
                bt_stripe__Balance_Due_Amount__c, LastModifiedDate, bt_stripe__Tax_Amount__c, 
                conference360__Event__r.L3__c, bt_stripe__Bill_To__r.Computed_ID__c, bt_Stripe__Status__c,
                (SELECT Id, bt_stripe__Sales_Document__c, bt_stripe__Sort_Order__c, conference360__Attendee__c,
                        conference360__Attendee__r.conference360__Account__r.Computed_ID__c,
                        bt_stripe__Description__c, bt_stripe__Quantity__c, bt_stripe__List_Price__c, 
                        bt_stripe__Tax_Amount__c, bt_stripe__Item_Name__c, Line_Item_Status__c,
                        bt_stripe__Product__c, bt_stripe__Product__r.ProductCode, bt_stripe__Product__r.Product_Code_Base__c,
                        bt_stripe__Sales_Document__r.Name, bt_stripe__Sales_Document__r.externalId__c,
                        CreatedDate, LastModifiedDate,
                        conference360__Event_Item__r.conference360__Product__c, 
                        conference360__Event_Item__r.conference360__Product__r.ProductCode, 
                        conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c
                    FROM bt_stripe__Sales_Document_Items2__r)
            FROM bt_stripe__Sales_Document__c 
            WHERE Id IN :salesDocumentIds
            LIMIT 1
        ];
        
        if (orderDocs.isEmpty()) {
            return null;
        }
        
        bt_stripe__Sales_Document__c orderDoc = orderDocs[0];
        CSISIntegrationModels.CsisOrderData orderModel = new CSISIntegrationModels.CsisOrderData(orderDoc);
        
        String orderStatus = 'A'; 
        boolean hasActiveAttendees = false;
        boolean hasRegisteredAttendees = false;

        for (conference360__Attendee__c attendee : attendees) {
            if (attendee.conference360__Registration_Status__c == 'Registered') {
                hasRegisteredAttendees = true;
                hasActiveAttendees = true;
            } else if (attendee.conference360__Registration_Status__c != null && 
                    (attendee.conference360__Registration_Status__c.contains('Cancel'))) {
            } else {
                hasActiveAttendees = true; 
            }
        }

        if (hasRegisteredAttendees || hasActiveAttendees) {
            orderStatus = 'A';
        } else {
            orderStatus = 'X';
        }

        orderModel.OrderStatus = orderStatus;
        
        orderModel.OrderItems = new List<CSISIntegrationModels.OrderItem>();
        if (orderDoc.bt_stripe__Sales_Document_Items2__r != null) {
            for (bt_stripe__Line_Item__c lineItem : orderDoc.bt_stripe__Sales_Document_Items2__r) {
                CSISIntegrationModels.OrderItem itemModel = new CSISIntegrationModels.OrderItem(lineItem);
                
                for (conference360__Attendee__c attendee : attendees) {
                    if (attendee.Id == lineItem.conference360__Attendee__c) {
                        if (attendee.conference360__Registration_Status__c == 'Cancelled' || 
                            attendee.conference360__Registration_Status__c == 'Cancelled - Substitute') {
                            itemModel.ItemStatus = 'X';
                        } else if (attendee.conference360__Registration_Status__c == 'Registered') {
                            itemModel.ItemStatus = 'O';
                        } else {
                            itemModel.ItemStatus = 'O';
                        }
                        break;
                    }
                }
                
                orderModel.OrderItems.add(itemModel);
            }
        }
        
        if (orderModel.OrderItems.isEmpty()) {
            return null;
        }
        
        return orderModel;
    }
}