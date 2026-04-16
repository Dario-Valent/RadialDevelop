public with sharing class VP_SendServiceRequestEmail {

    public class Request {
        @InvocableVariable(required=true)
        public Id workOrderId;

        // Optional overrides (only if you want flexibility in Flow later)
        @InvocableVariable(required=false)
        public String emailTemplateDeveloperName; // default: VP_RadialPowerServiceRequestWO

        @InvocableVariable(required=false)
        public String orgWideFromAddress; // default: service@radialpower.com
    }

    public class Result {
        @InvocableVariable public Id workOrderId;
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
    }

    @InvocableMethod(label='Send Service Request Email (WO Template)'
                     description='Sends VP_RadialPowerServiceRequestWO to WorkOrder.VP_ServiceProviderSiteContact__c using Org-Wide From Address.')
    public static List<Result> sendEmails(List<Request> requests) {
        List<Result> results = new List<Result>();
        if (requests == null || requests.isEmpty()) return results;

        // Collect WO Ids
        Set<Id> woIds = new Set<Id>();
        for (Request r : requests) {
            if (r != null && r.workOrderId != null) woIds.add(r.workOrderId);
        }
        if (woIds.isEmpty()) return results;

        // Query Work Orders (recipient comes from VP_ServiceProviderSiteContact__c)
        Map<Id, WorkOrder> woById = new Map<Id, WorkOrder>([
            SELECT Id, WorkOrderNumber, VP_ServiceProviderSiteContact__c
            FROM WorkOrder
            WHERE Id IN :woIds
        ]);

        // Determine template dev name / org-wide address (default if not provided)
        String templateDevName = 'VP_RadialPowerServiceRequestWO';
        String orgWideAddress  = 'dario.lizardi@valentpartners.com';

        for (Request r : requests) {
            if (r != null && !String.isBlank(r.emailTemplateDeveloperName)) {
                templateDevName = r.emailTemplateDeveloperName.trim();
                break;
            }
        }
        for (Request r : requests) {
            if (r != null && !String.isBlank(r.orgWideFromAddress)) {
                orgWideAddress = r.orgWideFromAddress.trim();
                break;
            }
        }

        // Get Email Template Id by DeveloperName (preferred) or Name fallback
        Id templateId;
        List<EmailTemplate> templ = [SELECT Id, DeveloperName, Name FROM EmailTemplate WHERE DeveloperName = :templateDevName OR Name = :templateDevName LIMIT 1];
        if (!templ.isEmpty()) templateId = templ[0].Id;

        // Get Org-Wide Email Address Id by Address
        Id oweaId;
        List<OrgWideEmailAddress> owea = [
            SELECT Id, Address
            FROM OrgWideEmailAddress
            WHERE Address = :orgWideAddress
            LIMIT 1
        ];
        if (!owea.isEmpty()) oweaId = owea[0].Id;

        // If template or OWEA missing, fail all early (clear error back to Flow)
        if (templateId == null || oweaId == null) {
            for (Request r : requests) {
                Result res = new Result();
                res.workOrderId = (r == null ? null : r.workOrderId);
                res.success = false;

                List<String> errs = new List<String>();
                if (templateId == null) errs.add('EmailTemplate not found (DeveloperName/Name): ' + templateDevName);
                if (oweaId == null) errs.add('OrgWideEmailAddress not found: ' + orgWideAddress);
                res.message = String.join(errs, ' | ');

                results.add(res);
            }
            return results;
        }

        // Build emails
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        List<Id> emailWoOrder = new List<Id>(); // keeps ordering for results mapping

        for (Request r : requests) {
            Result res = new Result();
            res.workOrderId = (r == null ? null : r.workOrderId);

            if (r == null || r.workOrderId == null) {
                res.success = false;
                res.message = 'Missing workOrderId.';
                results.add(res);
                continue;
            }

            WorkOrder wo = woById.get(r.workOrderId);
            if (wo == null) {
                res.success = false;
                res.message = 'WorkOrder not found or not accessible.';
                results.add(res);
                continue;
            }

            if (wo.VP_ServiceProviderSiteContact__c == null) {
                res.success = false;
                res.message = 'WorkOrder.VP_ServiceProviderSiteContact__c is blank (no Contact recipient).';
                results.add(res);
                continue;
            }

            Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
            msg.setTemplateId(templateId);
            msg.setWhatId(wo.Id); // relatedTo = WorkOrder
            msg.setTargetObjectId(wo.VP_ServiceProviderSiteContact__c); // recipient Contact
            msg.setOrgWideEmailAddressId(oweaId);
 

            // Important: required to avoid “missing target” issues when using templates
            msg.setTreatTargetObjectAsRecipient(true);

            emails.add(msg);
            emailWoOrder.add(wo.Id);

            res.success = true;   // provisional; final status after sendEmail
            res.message = 'Queued for send.';
            results.add(res);
        }

        // Send emails (partial success)
        if (!emails.isEmpty()) {
            Messaging.SendEmailResult[] sendResults = Messaging.sendEmail(emails, false);

            // Update corresponding Result rows (only those queued)
            Integer sendIdx = 0;
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].success == true && results[i].message == 'Queued for send.') {
                    Messaging.SendEmailResult sr = sendResults[sendIdx];
                    if (!sr.isSuccess()) {
                        results[i].success = false;
                        List<String> errs = new List<String>();
                        for (Messaging.SendEmailError e : sr.getErrors()) {
                            errs.add(e.getMessage());
                        }
                        results[i].message = 'Send failed: ' + String.join(errs, ' | ');
                    } else {
                        results[i].message = 'Sent.';
                    }
                    sendIdx++;
                }
            }
        }

        return results;
    }
}