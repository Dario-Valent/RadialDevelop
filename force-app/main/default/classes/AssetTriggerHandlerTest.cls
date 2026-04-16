@IsTest
private class AssetTriggerHandlerTest {

    private static Integer callCount = 0;
    private static Map<String, String> lastPayload;

    @testSetup
    static void setupData() {
        TestDataFactory.makeAccount();
        TestDataFactory.makeProduct();
    }

    private class MockTemplateProcessor implements AssetTriggerHandler.ITemplateProcessor {
        public void process(Map<String, String> recordIdVsTemplateName) {
            callCount++;
            lastPayload = new Map<String, String>(recordIdVsTemplateName);
        }
    }

    private static Account getSetupAccount() {
        return [SELECT Id FROM Account LIMIT 1];
    }

    private static Product2 getSetupProduct() {
        return [SELECT Id FROM Product2 LIMIT 1];
    }

    @IsTest
    static void afterInsert_systemRt_sendsAssetFoldersTemplate() {
        // Arrange
        AssetTriggerHandler.processor = new MockTemplateProcessor();

        Account acc = getSetupAccount();
        Product2 prod = getSetupProduct();

        Id systemRtId = TestDataFactory.getAssetRecordTypeIdByDevName('VP_System_Asset');
        Assert.areNotEqual(null, systemRtId, 'Missing Asset Record Type VP_System_Asset in this org.');

        callCount = 0;
        lastPayload = null;

        // Act
        Test.startTest();
        Asset a1 = TestDataFactory.makeAsset(acc.Id, prod.Id, systemRtId);
        Test.stopTest();

        // Assert
        Assert.areEqual(1, callCount, 'Processor should be called exactly once.');
        Assert.isTrue(lastPayload != null, 'Payload should not be null.');
        Assert.isTrue(lastPayload.containsKey(String.valueOf(a1.Id)), 'Payload should include the inserted Asset Id.');
        Assert.areEqual('Asset Folders', lastPayload.get(String.valueOf(a1.Id)), 'Template name mismatch.');
    }

    @IsTest
    static void afterInsert_otherRt_doesNotCallProcessor() {
        // Arrange
        AssetTriggerHandler.processor = new MockTemplateProcessor();

        Account acc = getSetupAccount();
        Product2 prod = getSetupProduct();

        Id systemRtId = TestDataFactory.getAssetRecordTypeIdByDevName('VP_System_Asset');
        Assert.areNotEqual(null, systemRtId, 'Missing Asset Record Type VP_System_Asset in this org.');

        Id otherRtId;
        for (RecordType rt : [
            SELECT Id
            FROM RecordType
            WHERE SObjectType = 'Asset'
              AND DeveloperName != 'VP_System_Asset'
            LIMIT 1
        ]) {
            otherRtId = rt.Id;
        }
        if (otherRtId == null) return;

        Asset parentA = TestDataFactory.makeParentAssetForChild(acc.Id, prod.Id);

        callCount = 0;
        lastPayload = null;

        // Act
        Test.startTest();
        TestDataFactory.makeAssetWithParent(acc.Id, prod.Id, otherRtId, parentA.Id);
        Test.stopTest();

        // Assert
        Assert.areEqual(0, callCount, 'Processor should not be called for other record types.');
    }
}