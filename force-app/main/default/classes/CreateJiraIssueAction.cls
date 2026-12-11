/**
 * CreateJiraIssueAction
 *
 * Invocable action "Create Jira Issue from Case" for Flow and Agentforce.
 * Creates a Jira issue with the Case details and a link back to the Case,
 * then stores the issue key and status on the Case.
 */
public with sharing class CreateJiraIssueAction {

    public class Request {
        @InvocableVariable(required=true label='Case Id')
        public Id caseId;

        @InvocableVariable(required=true label='Jira project key' description='For example SUP')
        public String projectKey;

        @InvocableVariable(label='Issue type' description='Defaults to Task')
        public String issueType;
    }

    public class Result {
        @InvocableVariable(label='Jira issue key')
        public String issueKey;

        @InvocableVariable(label='Error message')
        public String errorMessage;
    }

    @InvocableMethod(
        label='Create Jira Issue from Case'
        description='Creates a Jira issue from a Case and saves the issue key on the Case.'
        category='Jira'
        callout=true
    )
    public static List<Result> createIssues(List<Request> requests) {
        Set<Id> caseIds = new Set<Id>();
        for (Request req : requests) {
            caseIds.add(req.caseId);
        }
        Map<Id, Case> casesById = new Map<Id, Case>([
            SELECT Id, CaseNumber, Subject, Description, Priority, Jira_Issue_Key__c
              FROM Case
             WHERE Id IN :caseIds
              WITH USER_MODE
        ]);

        // All callouts first, then one update: Salesforce does not allow a callout after DML.
        List<Result> results = new List<Result>();
        List<Case> toUpdate = new List<Case>();
        for (Request req : requests) {
            Result result = new Result();
            Case record = casesById.get(req.caseId);
            if (record == null) {
                result.errorMessage = 'Case not found or not accessible: ' + req.caseId;
            } else if (String.isNotBlank(record.Jira_Issue_Key__c)) {
                result.issueKey = record.Jira_Issue_Key__c;
                result.errorMessage = 'Case already linked to ' + record.Jira_Issue_Key__c;
            } else {
                try {
                    result.issueKey = JiraService.createIssue(
                        req.projectKey, req.issueType, buildSummary(record), buildDescription(record));
                    toUpdate.add(new Case(
                        Id = record.Id, Jira_Issue_Key__c = result.issueKey, Jira_Status__c = 'To Do'));
                } catch (Exception e) {
                    result.errorMessage = e.getMessage();
                }
            }
            results.add(result);
        }

        if (!toUpdate.isEmpty()) {
            Database.update(toUpdate, true, AccessLevel.USER_MODE);
        }
        return results;
    }

    @TestVisible
    private static String buildSummary(Case record) {
        return '[Case ' + record.CaseNumber + '] ' + (String.isBlank(record.Subject) ? 'No subject' : record.Subject);
    }

    @TestVisible
    private static String buildDescription(Case record) {
        return String.join(new List<String>{
            String.isBlank(record.Description) ? 'No description.' : record.Description,
            'Priority: ' + (String.isBlank(record.Priority) ? '-' : record.Priority),
            'Salesforce Case: ' + URL.getOrgDomainUrl().toExternalForm() + '/' + record.Id
        }, '\n');
    }
}
