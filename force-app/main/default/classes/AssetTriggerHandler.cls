public with sharing class AssetTriggerHandler {

    @TestVisible
    static ITemplateProcessor processor = new XfilesTemplateProcessor();

    public static void afterInsert(List<Asset> newList) {
        if (newList == null || newList.isEmpty()) return;

        Id systemRtId =
            Schema.SObjectType.Asset
                .getRecordTypeInfosByDeveloperName()
                .get('VP_System_Asset')
                .getRecordTypeId();

        Map<String, String> recordIdVsTemplateName = new Map<String, String>();

        for (Asset a : newList) {
            if (a.RecordTypeId == systemRtId) {
                recordIdVsTemplateName.put(String.valueOf(a.Id), 'Asset Folders');
            }
        }

        if (!recordIdVsTemplateName.isEmpty()) {
            processor.process(recordIdVsTemplateName);
        }
    }

    public interface ITemplateProcessor {
        void process(Map<String, String> recordIdVsTemplateName);
    }

    public class XfilesTemplateProcessor implements ITemplateProcessor {
        public void process(Map<String, String> recordIdVsTemplateName) {
            try {
                XFILES.XFP_ProcessTemplateBatchHandler.processTemplate(recordIdVsTemplateName);
            } catch (Exception e) {
                System.debug('Error at '+e.getMessage());
            }
        }
    }
}