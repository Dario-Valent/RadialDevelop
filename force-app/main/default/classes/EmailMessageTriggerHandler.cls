public with sharing class EmailMessageTriggerHandler {

    private static final String CASE_STATUS_NEW = 'Email Received';
    private static final String TASK_STATUS_COMPLETED = 'Completed';

    private static Boolean isExecuting = false;

    public static void onAfterInsert(List<EmailMessage> newEmailMessages) {
        if (isExecuting || newEmailMessages == null || newEmailMessages.isEmpty()) {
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
        Map<Id, EmailMessage> eligibleEmailsById = new Map<Id, EmailMessage>();
        Map<Id, EmailMessage> firstEmailByClosedCaseId = new Map<Id, EmailMessage>();
        Set<Id> closedParentCaseIds = new Set<Id>();

        collectEligibleEmails(
            newEmailMessages,
            eligibleEmailsById,
            firstEmailByClosedCaseId,
            closedParentCaseIds
        );

        if (closedParentCaseIds.isEmpty()) {
            return;
        }

        Map<Id, Case> closedCasesById = getClosedCasesById(closedParentCaseIds);

        if (closedCasesById.isEmpty()) {
            return;
        }

        Map<String, Contact> singleContactByEmail = getSingleContactByEmail(firstEmailByClosedCaseId);

        Map<Id, Id> targetCaseIdByClosedCaseId = getOrCreateTargetCases(
            closedCasesById,
            firstEmailByClosedCaseId,
            singleContactByEmail
        );

        if (targetCaseIdByClosedCaseId.isEmpty()) {
            return;
        }

        cloneEmailsToTargetCases(eligibleEmailsById.values(), targetCaseIdByClosedCaseId);
    }

    private static void collectEligibleEmails(
        List<EmailMessage> newEmailMessages,
        Map<Id, EmailMessage> eligibleEmailsById,
        Map<Id, EmailMessage> firstEmailByClosedCaseId,
        Set<Id> closedParentCaseIds
    ) {
        for (EmailMessage emailMessage : newEmailMessages) {
            if (!isEligibleInboundEmail(emailMessage)) {
                continue;
            }

            if (emailMessage.ParentId.getSObjectType() != Case.SObjectType) {
                continue;
            }

            eligibleEmailsById.put(emailMessage.Id, emailMessage);
            closedParentCaseIds.add(emailMessage.ParentId);

            if (!firstEmailByClosedCaseId.containsKey(emailMessage.ParentId)) {
                firstEmailByClosedCaseId.put(emailMessage.ParentId, emailMessage);
            }
        }
    }

    private static Map<Id, Case> getClosedCasesById(Set<Id> closedParentCaseIds) {
        return new Map<Id, Case>([
            SELECT Id,
                   AssetId,
                   Status,
                   IsClosed,
                   ParentId,
                   Subject,
                   Origin,
                   Priority,
                   Type,
                   OwnerId,
                   RecordTypeId,
                   AccountId,
                   ContactId,
                   SuppliedName,
                   SuppliedEmail,
                   Description
            FROM Case
            WHERE Id IN :closedParentCaseIds
              AND IsClosed = true
        ]);
    }

    private static Boolean isEligibleInboundEmail(EmailMessage emailMessage) {
        return emailMessage != null
            && emailMessage.Incoming == true
            && emailMessage.ParentId != null;
    }

    private static Map<String, Contact> getSingleContactByEmail(Map<Id, EmailMessage> firstEmailByClosedCaseId) {
        Set<String> normalizedEmails = new Set<String>();

        for (EmailMessage sourceEmail : firstEmailByClosedCaseId.values()) {
            String suppliedEmail = normalizeEmail(sourceEmail.FromAddress);

            if (!String.isBlank(suppliedEmail)) {
                normalizedEmails.add(suppliedEmail);
            }
        }

        if (normalizedEmails.isEmpty()) {
            return new Map<String, Contact>();
        }

        Map<String, List<Contact>> contactsByEmail = new Map<String, List<Contact>>();

        for (Contact currentContact : [
            SELECT Id, AccountId, Email
            FROM Contact
            WHERE Email IN :normalizedEmails
        ]) {
            String normalizedEmail = normalizeEmail(currentContact.Email);

            if (String.isBlank(normalizedEmail)) {
                continue;
            }

            if (!contactsByEmail.containsKey(normalizedEmail)) {
                contactsByEmail.put(normalizedEmail, new List<Contact>());
            }

            contactsByEmail.get(normalizedEmail).add(currentContact);
        }

        Map<String, Contact> singleContactByEmail = new Map<String, Contact>();

        for (String normalizedEmail : contactsByEmail.keySet()) {
            List<Contact> matchedContacts = contactsByEmail.get(normalizedEmail);

            if (matchedContacts.size() == 1) {
                singleContactByEmail.put(normalizedEmail, matchedContacts[0]);
            }
        }

        return singleContactByEmail;
    }

    private static Map<Id, Id> getOrCreateTargetCases(
        Map<Id, Case> closedCasesById,
        Map<Id, EmailMessage> firstEmailByClosedCaseId,
        Map<String, Contact> singleContactByEmail
    ) {
        Map<Id, Id> targetCaseIdByClosedCaseId = getExistingOpenChildCaseByClosedCaseId(closedCasesById.keySet());

        List<Case> casesToInsert = new List<Case>();
        List<Id> originalCaseIdsInOrder = new List<Id>();

        for (Case closedCase : closedCasesById.values()) {
            if (targetCaseIdByClosedCaseId.containsKey(closedCase.Id)) {
                continue;
            }

            EmailMessage sourceEmail = firstEmailByClosedCaseId.get(closedCase.Id);
            Case newCase = buildNewCase(closedCase, sourceEmail, singleContactByEmail);

            casesToInsert.add(newCase);
            originalCaseIdsInOrder.add(closedCase.Id);
        }

        if (!casesToInsert.isEmpty()) {
            insert casesToInsert;

            for (Integer i = 0; i < originalCaseIdsInOrder.size(); i++) {
                targetCaseIdByClosedCaseId.put(originalCaseIdsInOrder[i], casesToInsert[i].Id);
            }
        }

        return targetCaseIdByClosedCaseId;
    }

    private static Map<Id, Id> getExistingOpenChildCaseByClosedCaseId(Set<Id> closedCaseIds) {
        Map<Id, Id> targetCaseIdByClosedCaseId = new Map<Id, Id>();

        for (Case childCase : [
            SELECT Id, ParentId
            FROM Case
            WHERE ParentId IN :closedCaseIds
              AND IsClosed = false
            ORDER BY CreatedDate ASC
        ]) {
            if (!targetCaseIdByClosedCaseId.containsKey(childCase.ParentId)) {
                targetCaseIdByClosedCaseId.put(childCase.ParentId, childCase.Id);
            }
        }

        return targetCaseIdByClosedCaseId;
    }

    private static Case buildNewCase(Case closedCase, EmailMessage sourceEmail, Map<String, Contact> singleContactByEmail) {
        Case newCase = closedCase.clone(false, false, false, false);
        newCase.Status = CASE_STATUS_NEW;
        newCase.ParentId = closedCase.Id;
        newCase.ContactId = null;
        newCase.AccountId = null;
        newCase.SuppliedEmail = null;
        newCase.SuppliedName = null;

        if (sourceEmail == null) {
            return newCase;
        }

        String suppliedEmail = normalizeEmail(sourceEmail.FromAddress);

        newCase.Subject = sourceEmail.Subject;
        newCase.Description = getEmailBody(sourceEmail);
        newCase.SuppliedEmail = suppliedEmail;
        newCase.SuppliedName = sourceEmail.FromName;

        Contact matchedContact = singleContactByEmail.get(suppliedEmail);

        if (matchedContact != null) {
            newCase.ContactId = matchedContact.Id;
            newCase.AccountId = matchedContact.AccountId;
        }

        return newCase;
    }

    private static void cloneEmailsToTargetCases(
        List<EmailMessage> emailMessages,
        Map<Id, Id> targetCaseIdByClosedCaseId
    ) {
        List<Task> tasksToInsert = new List<Task>();
        List<EmailMessage> sourceEmailsInOrder = new List<EmailMessage>();
        List<Id> targetCaseIdsInOrder = new List<Id>();

        for (EmailMessage sourceEmail : emailMessages) {
            Id targetCaseId = targetCaseIdByClosedCaseId.get(sourceEmail.ParentId);

            if (targetCaseId == null) {
                continue;
            }

            tasksToInsert.add(new Task(
                WhatId = targetCaseId,
                Subject = sourceEmail.Subject,
                Description = getEmailBody(sourceEmail),
                Status = TASK_STATUS_COMPLETED
            ));

            sourceEmailsInOrder.add(sourceEmail);
            targetCaseIdsInOrder.add(targetCaseId);
        }

        if (tasksToInsert.isEmpty()) {
            return;
        }

        insert tasksToInsert;

        List<EmailMessage> clonedEmailsToInsert = new List<EmailMessage>();

        for (Integer i = 0; i < sourceEmailsInOrder.size(); i++) {
            EmailMessage sourceEmail = sourceEmailsInOrder[i];

            EmailMessage clonedEmail = sourceEmail.clone(false, true, false, false);
            clonedEmail.ParentId = targetCaseIdsInOrder[i];
            clonedEmail.RelatedToId = targetCaseIdsInOrder[i];
            clonedEmail.ActivityId = tasksToInsert[i].Id;

            clonedEmailsToInsert.add(clonedEmail);
        }

        if (!clonedEmailsToInsert.isEmpty()) {
            EmailMessageCaseStatusHandler.bypassProcessing = true;
        
            try {
                insert clonedEmailsToInsert;
            } finally {
                EmailMessageCaseStatusHandler.bypassProcessing = false;
            }
        }
    }

    private static String getEmailBody(EmailMessage emailMessage) {
        return String.isBlank(emailMessage.TextBody)
            ? emailMessage.HtmlBody
            : emailMessage.TextBody;
    }

    private static String normalizeEmail(String emailValue) {
        return String.isBlank(emailValue) ? null : emailValue.trim().toLowerCase();
    }
}