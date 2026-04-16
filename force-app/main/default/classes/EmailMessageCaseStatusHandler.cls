public with sharing class EmailMessageCaseStatusHandler {

    public static Boolean bypassProcessing = false;

    private static final String CASE_STATUS_REPLY_RECEIVED = 'Email Received';
    private static final String CASE_STATUS_AWAITING_REPLY = 'Awaiting Reply';

    private static Boolean isExecuting = false;

    public static void onAfterInsert(List<EmailMessage> newEmailMessages) {
        if (bypassProcessing || isExecuting || newEmailMessages == null || newEmailMessages.isEmpty()) {
            return;
        }

        isExecuting = true;

        try {
            processAfterInsert(newEmailMessages);
        } finally {
            isExecuting = false;
        }
    }

    private static void processAfterInsert(List<EmailMessage> newEmailMessages) {
        Map<Id, EmailMessage> latestRelevantEmailByCaseId = getLatestRelevantEmailByCaseId(newEmailMessages);

        if (latestRelevantEmailByCaseId.isEmpty()) {
            return;
        }

        List<Case> casesToUpdate = buildCasesToUpdate(latestRelevantEmailByCaseId);

        if (!casesToUpdate.isEmpty()) {
            update casesToUpdate;
        }
    }

    private static Map<Id, EmailMessage> getLatestRelevantEmailByCaseId(List<EmailMessage> newEmailMessages) {
        Map<Id, EmailMessage> latestRelevantEmailByCaseId = new Map<Id, EmailMessage>();

        for (EmailMessage emailMessage : newEmailMessages) {
            if (!shouldProcessEmail(emailMessage)) {
                continue;
            }

            latestRelevantEmailByCaseId.put(emailMessage.ParentId, emailMessage);
        }

        return latestRelevantEmailByCaseId;
    }

    private static Boolean shouldProcessEmail(EmailMessage emailMessage) {
        return emailMessage != null
            && emailMessage.ParentId != null
            && emailMessage.ParentId.getSObjectType() == Case.SObjectType;
    }

    private static List<Case> buildCasesToUpdate(Map<Id, EmailMessage> latestRelevantEmailByCaseId) {
        List<Case> casesToUpdate = new List<Case>();

        for (Case currentCase : [
            SELECT Id, IsClosed, Status
            FROM Case
            WHERE Id IN :latestRelevantEmailByCaseId.keySet()
              AND IsClosed = false
        ]) {
            EmailMessage drivingEmail = latestRelevantEmailByCaseId.get(currentCase.Id);
            String targetStatus = getTargetStatus(drivingEmail);

            if (String.isBlank(targetStatus) || currentCase.Status == targetStatus) {
                continue;
            }

            casesToUpdate.add(new Case(
                Id = currentCase.Id,
                Status = targetStatus
            ));
        }

        return casesToUpdate;
    }

    private static String getTargetStatus(EmailMessage emailMessage) {
        if (emailMessage == null) {
            return null;
        }

        if (emailMessage.Incoming == true) {
            return CASE_STATUS_REPLY_RECEIVED;
        }

        return CASE_STATUS_AWAITING_REPLY;
    }
}