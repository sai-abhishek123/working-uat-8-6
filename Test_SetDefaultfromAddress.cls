@isTest
private class Test_SetDefaultfromAddress {

    @isTest
    static void testBeforeInsertSetsDefaultFromAddress() {
        conference360__Event__c newEvent = new conference360__Event__c(
            Name = 'Test Event'
        );

        insert newEvent;

        conference360__Event__c insertedEvent = [SELECT Id, conference360__Automated_Email_From_Address__c FROM conference360__Event__c WHERE Id = :newEvent.Id];
        System.assertEquals('registration@cerc.wisc.edu', insertedEvent.conference360__Automated_Email_From_Address__c,
            'The Automated Email From Address should be set to the default value on insert.');
    }

    @isTest
    static void testBeforeUpdateSetsDefaultFromAddress() {
        conference360__Event__c eventToUpdate = new conference360__Event__c(
            Name = 'Test Event',
            conference360__Automated_Email_From_Address__c = 'custom@domain.com'
        );
        insert eventToUpdate;

        eventToUpdate.Name = 'Updated Event Name';

        update eventToUpdate;

        conference360__Event__c updatedEvent = [SELECT Id, conference360__Automated_Email_From_Address__c FROM conference360__Event__c WHERE Id = :eventToUpdate.Id];
        System.assertEquals('registration@cerc.wisc.edu', updatedEvent.conference360__Automated_Email_From_Address__c,
            'The Automated Email From Address should be reset to the default value on update.');
    }
}
