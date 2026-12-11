/**
 * JiraStatusSyncJob
 *
 * Keeps Case.Jira_Status__c in step with Jira.
 * Schedule it once (see README); each run checks open Cases linked to Jira
 * and saves any status that changed.
 *
 *   System.schedule('Jira status sync', '0 0 * * * ?', new JiraStatusSyncJob());
 */
public with sharing class JiraStatusSyncJob implements Schedulable, Queueable, Database.AllowsCallouts {

    /** Stay well under the limit of 100 callouts per transaction. */
    @TestVisible
    private static final Integer BATCH_SIZE = 90;

    /** Scheduled Apex cannot make callouts, so it starts the queueable part. */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new JiraStatusSyncJob());
    }

    public void execute(QueueableContext context) {
        List<Case> linked = [
            SELECT Id, Jira_Issue_Key__c, Jira_Status__c
              FROM Case
             WHERE Jira_Issue_Key__c != null AND IsClosed = false
             ORDER BY LastModifiedDate ASC
             LIMIT :BATCH_SIZE
        ];

        List<Case> changed = new List<Case>();
        for (Case record : linked) {
            try {
                String status = JiraService.getIssueStatus(record.Jira_Issue_Key__c);
                if (status != null && status != record.Jira_Status__c) {
                    changed.add(new Case(Id = record.Id, Jira_Status__c = status));
                }
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'Jira sync failed for ' + record.Jira_Issue_Key__c + ': ' + e.getMessage());
            }
        }

        if (!changed.isEmpty()) {
            Database.update(changed, false);
        }
    }
}
