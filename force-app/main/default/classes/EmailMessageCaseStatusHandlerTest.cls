@IsTest
private class EmailMessageCaseStatusHandlerTest {

    private static final String CASE_STATUS_NEW = 'New';
    private static final String CASE_STATUS_CLOSED = 'Closed';
    private static final String CASE_STATUS_REPLY_RECEIVED = 'Email Received';
    private static final String CASE_STATUS_AWAITING_REPLY = 'Awaiting Reply';

    @testSetup
    static void setupData() {
        TestDataFactory.makeClosedCase();
        TestDataFactory.makeOpenCaseEmail();
    }

    private static Case getSetupClosedCase() {
        return [
            SELECT Id, Status, ParentId, IsClosed
            FROM Case
            WHERE Status = :CASE_STATUS_CLOSED
            LIMIT 1
        ];
    }

    private static Case getSetupOpenCase() {
        return [
            SELECT Id, Status, ParentId, IsClosed
            FROM Case
            WHERE Status = :CASE_STATUS_REPLY_RECEIVED
              AND ParentId = null
            LIMIT 1
        ];
    }

    @IsTest
    static void afterInsert_inboundEmail_openCase_setsReplyReceived() {
        Case openCase = getSetupOpenCase();

        EmailMessage inboundEmail = TestDataFactory.buildInboundEmailMessage(openCase.Id);

        Test.startTest();
        insert inboundEmail;
        Test.stopTest();

        Case updatedCase = [
            SELECT Id, Status, IsClosed
            FROM Case
            WHERE Id = :openCase.Id
        ];

        Assert.isFalse(updatedCase.IsClosed, 'Case should remain open.');
        Assert.areEqual(
            CASE_STATUS_REPLY_RECEIVED,
            updatedCase.Status,
            'Inbound email should update Case status to Reply Received.'
        );
    }

    @IsTest
    static void afterInsert_outboundEmail_openCase_setsAwaitingReply() {
        Case openCase = getSetupOpenCase();

        EmailMessage outboundEmail = TestDataFactory.buildOutboundEmailMessage(openCase.Id);

        Test.startTest();
        insert outboundEmail;
        Test.stopTest();

        Case updatedCase = [
            SELECT Id, Status, IsClosed
            FROM Case
            WHERE Id = :openCase.Id
        ];

        Assert.isFalse(updatedCase.IsClosed, 'Case should remain open.');
        Assert.areEqual(
            CASE_STATUS_AWAITING_REPLY,
            updatedCase.Status,
            'Outbound email should update Case status to Awaiting Reply.'
        );
    }

    @IsTest
    static void afterInsert_inboundEmail_closedCase_doesNotUpdateStatus() {
        Case closedCase = getSetupClosedCase();

        EmailMessage inboundEmail = TestDataFactory.buildInboundEmailMessage(closedCase.Id);

        Test.startTest();
        insert inboundEmail;
        Test.stopTest();

        Case storedClosedCase = [
            SELECT Id, Status, IsClosed
            FROM Case
            WHERE Id = :closedCase.Id
        ];

        Assert.isTrue(storedClosedCase.IsClosed, 'Case should remain closed.');
        Assert.areEqual(
            CASE_STATUS_CLOSED,
            storedClosedCase.Status,
            'Closed Case status should not be changed by this handler.'
        );
    }

    @IsTest
    static void afterInsert_multipleEmailsSameOpenCase_lastEmailWins() {
        Case openCase = getSetupOpenCase();

        EmailMessage inboundEmail = TestDataFactory.buildInboundEmailMessage(openCase.Id);
        EmailMessage outboundEmail = TestDataFactory.buildOutboundEmailMessage(openCase.Id);

        Test.startTest();
        insert new List<EmailMessage>{ inboundEmail, outboundEmail };
        Test.stopTest();

        Case updatedCase = [
            SELECT Id, Status
            FROM Case
            WHERE Id = :openCase.Id
        ];

        Assert.areEqual(
            CASE_STATUS_AWAITING_REPLY,
            updatedCase.Status,
            'When multiple emails are inserted for the same Case, the last relevant email should drive the final status.'
        );
    }
}