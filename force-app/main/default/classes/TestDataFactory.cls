@IsTest
public class TestDataFactory {

    private static final String ACCOUNT_NAME = 'Test Account';
    private static final String PRODUCT_NAME = 'Test Product';
    private static final String CASE_STATUS_NEW = 'New';
    private static final String CASE_STATUS_RECEIVED = 'Email Received';
    private static final String CASE_STATUS_CLOSED = 'Closed';
    private static final String CASE_ORIGIN_EMAIL = 'Email';
    private static final String DEFAULT_CASE_SUBJECT = 'Test Case';
    private static final String DEFAULT_EMAIL_SUBJECT = 'Test Email Subject';
    private static final String DEFAULT_EMAIL_BODY = 'Test Email Body';
    private static final String DEFAULT_FROM_ADDRESS = 'customer@test.com';
    private static final String DEFAULT_TO_ADDRESS = 'support@test.com';

    public static Account makeAccount() {
        Account a = new Account(
            Name = ACCOUNT_NAME
        );
        insert a;
        return a;
    }

    public static Product2 makeProduct() {
        Product2 p = new Product2(
            Name = PRODUCT_NAME,
            IsActive = true
        );
        insert p;
        return p;
    }

    public static Id getAssetRecordTypeIdByDevName(String devName) {
        List<RecordType> rts = [
            SELECT Id
            FROM RecordType
            WHERE SObjectType = 'Asset'
              AND DeveloperName = :devName
            LIMIT 1
        ];
        return rts.isEmpty() ? null : rts[0].Id;
    }

    public static Asset makeAsset(Id accountId, Id productId, Id recordTypeId) {
        Asset a = new Asset(
            Name = 'Test Asset',
            AccountId = accountId,
            Product2Id = productId,
            RecordTypeId = recordTypeId
        );
        insert a;
        return a;
    }

    public static Asset makeParentAssetForChild(Id accountId, Id productId) {
        Id systemRtId = getAssetRecordTypeIdByDevName('VP_System_Asset');

        Asset parentA = new Asset(
            Name = 'Parent Asset',
            AccountId = accountId,
            Product2Id = productId,
            RecordTypeId = systemRtId
        );
        insert parentA;
        return parentA;
    }

    public static Asset makeAssetWithParent(Id accountId, Id productId, Id recordTypeId, Id parentAssetId) {
        Asset childA = new Asset(
            Name = 'Child Asset',
            AccountId = accountId,
            Product2Id = productId,
            InstallDate = System.Today(),
            RecordTypeId = recordTypeId,
            ParentId = parentAssetId
        );
        insert childA;
        return childA;
    }

    public static Case makeCase(String statusValue) {
        Case c = new Case(
            Subject = DEFAULT_CASE_SUBJECT,
            Status = statusValue,
            Origin = CASE_ORIGIN_EMAIL
        );
        insert c;
        return c;
    }

    public static Case makeClosedCase() {
        return makeCase(CASE_STATUS_CLOSED);
    }

    public static Case makeOpenCaseEmail() {
        return makeCase(CASE_STATUS_RECEIVED);
    }
    
    public static Case makeOpenCase() {
        return makeCase(CASE_STATUS_NEW);
    }

    public static EmailMessage buildInboundEmailMessage(Id parentCaseId) {
        return new EmailMessage(
            ParentId = parentCaseId,
            RelatedToId = parentCaseId,
            Incoming = true,
            FromAddress = DEFAULT_FROM_ADDRESS,
            ToAddress = DEFAULT_TO_ADDRESS,
            Subject = DEFAULT_EMAIL_SUBJECT,
            TextBody = DEFAULT_EMAIL_BODY,
            MessageDate = System.now()
        );
    }
    
    public static EmailMessage buildOutboundEmailMessage(Id parentCaseId) {
        return new EmailMessage(
            ParentId = parentCaseId,
            RelatedToId = parentCaseId,
            Incoming = false,
            FromAddress = 'agent@test.com',
            ToAddress = 'customer@test.com',
            Subject = 'Agent Reply',
            TextBody = 'Outbound reply from agent',
            MessageDate = System.now()
        );
    }
}