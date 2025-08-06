public class SalesDocumentTriggerHandler {
    public static Set<Id> processedDocIds = new Set<Id>();
    private static Boolean isExecuting = false;
    
    public static void handleBeforeInsert(List<bt_stripe__Sales_Document__c> newDocs) {
        for (bt_stripe__Sales_Document__c doc : newDocs) {
            if (String.isBlank(doc.externalId__c)) {
                doc.externalId__c = String.valueOf(DateTime.now().getTime()) + '-' + 
                                   String.valueOf(Math.round(Math.random() * 10000));
            }
        }
    }
      
    public static void handleAfterUpdate(List<bt_stripe__Sales_Document__c> newDocs, Map<Id, bt_stripe__Sales_Document__c> oldMap) {
        if (CSISIntegrationManager.shouldSkipParentTrigger()) {
            CSISIntegrationManager.setSkipParentTrigger(false);
            return;
        }
        
        Boolean isLineItemUpdate = CSISIntegrationManager.isLineItemProcessing();
        
        if (isExecuting) return;
        isExecuting = true;
        
        try {
            List<Id> docsToProcess = new List<Id>();
            
            for (bt_stripe__Sales_Document__c doc : newDocs) {
                if (processedDocIds.contains(doc.Id)) {
                    continue;
                }
                
                bt_stripe__Sales_Document__c oldDoc = oldMap.get(doc.Id);
                
                Boolean hasLineItems = hasLineItems(doc.Id);
                
                if (String.isNotBlank(doc.externalId__c) && doc.conference360__Event__c != null &&
                    hasLineItems && !OrderTriggerHandler.processedOrderIds.contains(doc.Id) &&
                    (doc.bt_stripe__Payment_Status__c != oldDoc.bt_stripe__Payment_Status__c ||
                     doc.bt_stripe__Balance_Paid_Amount__c != oldDoc.bt_stripe__Balance_Paid_Amount__c ||
                     doc.bt_stripe__Balance_Due_Amount__c != oldDoc.bt_stripe__Balance_Due_Amount__c ||
                     doc.bt_stripe__Total_Amount__c != oldDoc.bt_stripe__Total_Amount__c)) {
                    
                    docsToProcess.add(doc.Id);
                    processedDocIds.add(doc.Id);
                    OrderTriggerHandler.processedOrderIds.add(doc.Id);
                }
            }
            
            if (!docsToProcess.isEmpty()) {
                if (isLineItemUpdate) {
                    List<String> externalIds = getExternalIds(docsToProcess);
                    if (!externalIds.isEmpty()) {
                        for (String externalId : externalIds) {
                            CSISIntegrationManager.markRecordProcessed(externalId);
                        }
                        System.enqueueJob(new CSISOrderQueueable(externalIds));
                    }
                } else {
                    sendInvoicesToCSIS(docsToProcess);
                }
            }
        } finally {
            isExecuting = false;
        }
    }
    
    private static Boolean hasLineItems(Id docId) {
        Integer itemCount = [
            SELECT COUNT() 
            FROM bt_stripe__Line_Item__c 
            WHERE bt_stripe__Sales_Document__c = :docId
        ];
        return itemCount > 0;
    }
    
    private static List<String> getExternalIds(List<Id> docIds) {
        List<bt_stripe__Sales_Document__c> documents = [
            SELECT Id, externalId__c
            FROM bt_stripe__Sales_Document__c 
            WHERE Id IN :docIds
        ];
        
        List<String> externalIds = new List<String>();
        for (bt_stripe__Sales_Document__c doc : documents) {
            if (String.isNotBlank(doc.externalId__c)) {
                externalIds.add(doc.externalId__c);
            }
        }
        
        return externalIds;
    }
    
    public static void sendInvoicesToCSIS(List<Id> docIds) {
        if (docIds == null || docIds.isEmpty()) {
            return;
        }
        
        List<bt_stripe__Sales_Document__c> documents = [
            SELECT Id, externalId__c, Name
            FROM bt_stripe__Sales_Document__c 
            WHERE Id IN :docIds
        ];
        
        List<String> externalIds = new List<String>();
        
        for (bt_stripe__Sales_Document__c doc : documents) {
            if (String.isNotBlank(doc.externalId__c) && 
                !CSISIntegrationManager.isRecordProcessed(doc.externalId__c) &&
                !CSISOrderQueueable.isIdInProgress(doc.externalId__c)) {
                
                externalIds.add(doc.externalId__c);
                CSISIntegrationManager.markRecordProcessed(doc.externalId__c);
            }
        }
        
        if (!externalIds.isEmpty()) {
            System.enqueueJob(new CSISOrderQueueable(externalIds));
        }
    }
}