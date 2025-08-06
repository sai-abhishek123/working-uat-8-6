trigger EventTrigger on conference360__Event__c (after insert, after update) {
    
    if (Trigger.isAfter && Trigger.isInsert) {
        EventTriggerHandler.handleAfterInsert(Trigger.new);
    }
    
    if (Trigger.isAfter && Trigger.isUpdate) {
        EventTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
    }
}