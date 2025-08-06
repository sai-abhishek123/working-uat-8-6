@isTest
public class Test_CSISIntegrationManager {

    @isTest static void test_flagSettersAndGetters() {
        System.assertEquals(false, CSISIntegrationManager.isLineItemProcessing());
        System.assertEquals(false, CSISIntegrationManager.shouldSkipParentTrigger());
        System.assertEquals(false, CSISIntegrationManager.shouldSkipAttendeeTrigger());
        System.assertEquals(null, CSISIntegrationManager.getRegistrationStatus());

        CSISIntegrationManager.setLineItemProcessing(true);
        CSISIntegrationManager.setSkipParentTrigger(true);
        CSISIntegrationManager.setSkipAttendeeTrigger(true);
        CSISIntegrationManager.setRegistrationStatus('Registered');

        System.assertEquals(true, CSISIntegrationManager.isLineItemProcessing());
        System.assertEquals(true, CSISIntegrationManager.shouldSkipParentTrigger());
        System.assertEquals(true, CSISIntegrationManager.shouldSkipAttendeeTrigger());
        System.assertEquals('Registered', CSISIntegrationManager.getRegistrationStatus());
    }

    @isTest static void test_resetState() {
        CSISIntegrationManager.setLineItemProcessing(true);
        CSISIntegrationManager.setSkipParentTrigger(true);
        CSISIntegrationManager.setSkipAttendeeTrigger(true);
        CSISIntegrationManager.markRecordProcessed('EXT-123');

        CSISIntegrationManager.resetState();

        System.assertEquals(false, CSISIntegrationManager.isLineItemProcessing());
        System.assertEquals(false, CSISIntegrationManager.shouldSkipParentTrigger());
        System.assertEquals(false, CSISIntegrationManager.shouldSkipAttendeeTrigger());
        System.assertEquals(false, CSISIntegrationManager.isRecordProcessed('EXT-123'));
    }

    @isTest static void test_recordProcessingFlags() {
        String extId = 'ORD-001';

        System.assertEquals(false, CSISIntegrationManager.isRecordProcessed(extId));

        CSISIntegrationManager.markRecordProcessed(extId);
        System.assertEquals(true, CSISIntegrationManager.isRecordProcessed(extId));

        CSISIntegrationManager.setLineItemProcessing(true);
        System.assertEquals(true, CSISIntegrationManager.isRecordProcessed('any-id'));
    }

    @isTest static void test_processOrder_withInvalidInput() {
        Boolean result = CSISIntegrationManager.processOrder(null, true);
        System.assertEquals(false, result);

        result = CSISIntegrationManager.processOrder('', true);
        System.assertEquals(false, result);

        String extId = 'ORD-002';
        CSISIntegrationManager.markRecordProcessed(extId);
        result = CSISIntegrationManager.processOrder(extId, true);
        System.assertEquals(false, result);

        result = CSISIntegrationManager.processOrder('ORD-003', false);
        System.assertEquals(false, result);
    }

    @isTest static void test_processOrder_enqueueSuccess() {
        Test.startTest();

        String extId = 'ORD-004';
        Boolean result = CSISIntegrationManager.processOrder(extId, true);

        Test.stopTest();

        System.assertEquals(true, result);
    }
}