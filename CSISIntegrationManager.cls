public class CSISIntegrationManager {
    @TestVisible
    private static Boolean isProcessingLineItems = false;
    private static Set<String> processedExternalIds = new Set<String>();
    private static Boolean skipParentTrigger = false;
    private static String registrationStatus;
    private static Boolean skipAttendeeTrigger = false;
    private static Set<String> processingOperations = new Set<String>();
    private static Set<Id> processedAttendeeIds = new Set<Id>();
    
    private static Boolean allowEventCountUpdates = false;

    public static void setAllowEventCountUpdates(Boolean allow) {
        allowEventCountUpdates = allow;
    }
    public static Boolean isAttendeeBeingProcessed(Id attendeeId) {
        return processedAttendeeIds.contains(attendeeId);
    }
    
    public static void markAttendeeAsProcessing(Id attendeeId) {
        processedAttendeeIds.add(attendeeId);
    }
    
    public static Boolean isOperationInProgress(String operationKey) {
        return processingOperations.contains(operationKey);
    }
    
    public static void startOperation(String operationKey) {
        processingOperations.add(operationKey);
    }
    
    public static void endOperation(String operationKey) {
        processingOperations.remove(operationKey);
    }

    public static Boolean isEventCountUpdateAllowed() {
        return allowEventCountUpdates;
    }

    public static void setSkipAttendeeTrigger(Boolean skip) {
        skipAttendeeTrigger = skip;
    }

    public static Boolean shouldSkipAttendeeTrigger() {
        return skipAttendeeTrigger;
    }
    
    public static void setRegistrationStatus(String status) {
        registrationStatus = status;
    }
    
    public static String getRegistrationStatus() {
        return registrationStatus;
    }
    
    public static void setSkipParentTrigger(Boolean skip) {
        skipParentTrigger = skip;
    }

    public static void resetState() {
        isProcessingLineItems = false;
        skipParentTrigger = false;
        skipAttendeeTrigger = false;
        allowEventCountUpdates = false;
        processedExternalIds.clear();
        processedAttendeeIds.clear();
        processingOperations.clear();
    }

    public static Boolean shouldSkipParentTrigger() {
        if (allowEventCountUpdates) {
            return false;
        }
        return skipParentTrigger;
    }

    public static Boolean isRecordProcessed(String externalId) {
        if (String.isBlank(externalId)) return false;
        if (isProcessingLineItems && !allowEventCountUpdates) return true;
        return processedExternalIds.contains(externalId);
    }
    
    public static void markRecordProcessed(String externalId) {
        if (String.isBlank(externalId)) return;
        processedExternalIds.add(externalId);
    }
    
    public static void setLineItemProcessing(Boolean isProcessing) {
        isProcessingLineItems = isProcessing;
    }
    
    public static Boolean isLineItemProcessing() {
        if (allowEventCountUpdates) {
            return false;
        }
        return isProcessingLineItems;
    }
    
    public static Boolean processOrder(String externalId, Boolean fromLineItem) {
        if (String.isBlank(externalId) || isRecordProcessed(externalId)) {
            return false;
        }
        
        markRecordProcessed(externalId);
        
        if (!fromLineItem) {
            return false;
        }
        
        if (CSISOrderQueueable.isIdInProgress(externalId)) {
            return false;
        }
        
        System.enqueueJob(new CSISOrderQueueable(externalId));
        return true;
    }
}