@isTest
private class Test_CSISUpdateOrderQueueable {

    @isTest
    static void testExecute() {
        bt_stripe__Sales_Document__c testOrder = new bt_stripe__Sales_Document__c();
        insert testOrder;

        CSISUpdateOrderQueueable queueableJob = new CSISUpdateOrderQueueable(testOrder.Id);
        
        Test.startTest();
        System.enqueueJob(queueableJob);
        Test.stopTest();

        bt_stripe__Sales_Document__c updatedOrder = [
            SELECT Id, Name
            FROM bt_stripe__Sales_Document__c
            WHERE Id = :testOrder.Id
        ];

        System.assertNotEquals(null, updatedOrder, 'The order record should exist after update.');
    }
}