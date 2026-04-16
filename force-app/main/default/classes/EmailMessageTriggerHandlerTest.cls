@IsTest
private class EmailMessageTriggerHandlerTest {

    private static final String CASE_STATUS_NEW = 'Email Received';
    private static final String CASE_STATUS_REPLY = 'Reply Received';
    private static final String CASE_STATUS_CLOSED = 'Closed';
    private static final String EMAIL_SUBJECT = 'Test Email Subject';
    private static final String EMAIL_BODY = 'Test Email Body';
    private static final String EMAIL_FROM = 'customer@test.com';
    private static final String EMAIL_TO = 'support@test.com';

    @testSetup
    static void setupData() {
        TestDataFactory.makeClosedCase();
        TestDataFactory.makeOpenCaseEmail();
    }

    private static Case getSetupClosedCase() {
        return [
            SELECT Id, Status, ParentId
            FROM Case
            WHERE Status = :CASE_STATUS_CLOSED
            LIMIT 1
        ];
    }

    private static Case getSetupOpenCase() {
        return [
            SELECT Id, Status, ParentId
            FROM Case
            WHERE Status = :CASE_STATUS_NEW
              AND ParentId = null
            LIMIT 1
        ];
    }

    @IsTest
    static void afterInsert_closedCase_createsChildCaseAndClonesEmail() {
        Case closedCase = getSetupClosedCase();

        EmailMessage originalEmail = TestDataFactory.buildInboundEmailMessage(closedCase.Id);

        Test.startTest();
        insert originalEmail;
        Test.stopTest();

        List<Case> childCases = [
            SELECT Id, ParentId, Status
            FROM Case
            WHERE ParentId = :closedCase.Id
        ];

        Assert.areEqual(1, childCases.size(), 'One new child Case should be created.');
        Assert.areEqual(CASE_STATUS_NEW, childCases[0].Status, 'The new Case should have Status = New.');

        List<EmailMessage> relatedEmails = [
            SELECT Id,
                   ParentId,
                   RelatedToId,
                   Incoming,
                   Subject,
                   TextBody,
                   FromAddress,
                   ToAddress
            FROM EmailMessage
            WHERE ParentId IN :new Set<Id>{ closedCase.Id, childCases[0].Id }
            ORDER BY CreatedDate ASC
        ];

        Assert.areEqual(2, relatedEmails.size(), 'There should be one original and one cloned EmailMessage.');

        EmailMessage storedOriginalEmail;
        EmailMessage clonedEmail;

        for (EmailMessage currentEmail : relatedEmails) {
            if (currentEmail.Id == originalEmail.Id) {
                storedOriginalEmail = currentEmail;
            } else if (currentEmail.ParentId == childCases[0].Id) {
                clonedEmail = currentEmail;
            }
        }

        Assert.isNotNull(storedOriginalEmail, 'The original EmailMessage should still exist.');
        Assert.areEqual(closedCase.Id, storedOriginalEmail.ParentId, 'The original EmailMessage should remain on the closed Case.');

        Assert.isNotNull(clonedEmail, 'The cloned EmailMessage should exist.');
    }

    @IsTest
    static void afterInsert_openCase_doesNothing() {
        Case openCase = getSetupOpenCase();

        EmailMessage originalEmail = TestDataFactory.buildInboundEmailMessage(openCase.Id);

        Test.startTest();
        insert originalEmail;
        Test.stopTest();

        Integer childCaseCount = [
            SELECT Count()
            FROM Case
            WHERE ParentId = :openCase.Id
        ];

        Integer relatedEmailCount = [
            SELECT Count()
            FROM EmailMessage
            WHERE ParentId = :openCase.Id
        ];

        Assert.areEqual(0, childCaseCount, 'No child Case should be created for an open Case.');
        Assert.areEqual(1, relatedEmailCount, 'No cloned EmailMessage should be created for an open Case.');
    }
}