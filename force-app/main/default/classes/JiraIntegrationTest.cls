@IsTest
private class JiraIntegrationTest {

    @TestSetup
    static void setup() {
        // Grant the new Case fields to the test user (setup DML in its own runAs block).
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new PermissionSetAssignment(
                AssigneeId = UserInfo.getUserId(),
                PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'Jira_Integration'].Id
            );
        }
        insert new Case(Subject = 'Export fails', Description = 'CSV export times out.\nHappens daily.', Priority = 'High');
    }

    private static CreateJiraIssueAction.Request requestFor(Id caseId) {
        CreateJiraIssueAction.Request req = new CreateJiraIssueAction.Request();
        req.caseId = caseId;
        req.projectKey = 'SUP';
        return req;
    }

    @IsTest
    static void createIssue_savesKeyOnCase() {
        Case record = [SELECT Id FROM Case LIMIT 1];
        JiraTestMock mock = new JiraTestMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        List<CreateJiraIssueAction.Result> results =
            CreateJiraIssueAction.createIssues(new List<CreateJiraIssueAction.Request>{ requestFor(record.Id) });
        Test.stopTest();

        Assert.areEqual('SUP-1', results[0].issueKey);
        Assert.isNull(results[0].errorMessage);

        Case updated = [SELECT Jira_Issue_Key__c, Jira_Status__c FROM Case WHERE Id = :record.Id];
        Assert.areEqual('SUP-1', updated.Jira_Issue_Key__c);
        Assert.areEqual('To Do', updated.Jira_Status__c);

        HttpRequest sent = mock.requests[0];
        Assert.areEqual('callout:Jira/rest/api/3/issue', sent.getEndpoint());
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(sent.getBody());
        Map<String, Object> fields = (Map<String, Object>) body.get('fields');
        Assert.isTrue(((String) fields.get('summary')).contains('Export fails'));
        Assert.areEqual('Task', ((Map<String, Object>) fields.get('issuetype')).get('name'));
    }

    @IsTest
    static void createIssue_skipsCaseAlreadyLinked() {
        Case record = [SELECT Id FROM Case LIMIT 1];
        update new Case(Id = record.Id, Jira_Issue_Key__c = 'SUP-9');
        JiraTestMock mock = new JiraTestMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        List<CreateJiraIssueAction.Result> results =
            CreateJiraIssueAction.createIssues(new List<CreateJiraIssueAction.Request>{ requestFor(record.Id) });
        Test.stopTest();

        Assert.areEqual('SUP-9', results[0].issueKey);
        Assert.isTrue(results[0].errorMessage.contains('already linked'));
        Assert.areEqual(0, mock.requests.size(), 'No callout should be made');
    }

    @IsTest
    static void createIssue_reportsApiError() {
        Case record = [SELECT Id FROM Case LIMIT 1];
        JiraTestMock mock = new JiraTestMock();
        mock.statusCode = 400;
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        List<CreateJiraIssueAction.Result> results =
            CreateJiraIssueAction.createIssues(new List<CreateJiraIssueAction.Request>{ requestFor(record.Id) });
        Test.stopTest();

        Assert.isNull(results[0].issueKey);
        Assert.isTrue(results[0].errorMessage.contains('400'));
        Assert.isNull([SELECT Jira_Issue_Key__c FROM Case WHERE Id = :record.Id].Jira_Issue_Key__c);
    }

    @IsTest
    static void addComment_postsToCommentEndpoint() {
        JiraTestMock mock = new JiraTestMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        JiraService.addComment('SUP-1', 'Customer confirmed the fix.');
        Test.stopTest();

        Assert.areEqual('callout:Jira/rest/api/3/issue/SUP-1/comment', mock.requests[0].getEndpoint());
    }

    @IsTest
    static void statusSync_updatesChangedStatus() {
        Case record = [SELECT Id FROM Case LIMIT 1];
        update new Case(Id = record.Id, Jira_Issue_Key__c = 'SUP-1', Jira_Status__c = 'To Do');
        Test.setMock(HttpCalloutMock.class, new JiraTestMock());

        Test.startTest();
        System.enqueueJob(new JiraStatusSyncJob());
        Test.stopTest();

        Assert.areEqual('In Progress', [SELECT Jira_Status__c FROM Case WHERE Id = :record.Id].Jira_Status__c);
    }

    @IsTest
    static void schedule_runsWithoutError() {
        Test.startTest();
        String jobId = System.schedule('Jira sync test', '0 0 * * * ?', new JiraStatusSyncJob());
        Test.stopTest();

        Assert.isNotNull(jobId);
    }

    @IsTest
    static void toAdf_skipsBlankLines() {
        Map<String, Object> doc = JiraService.toAdf('Line one\n\nLine two');
        Assert.areEqual('doc', doc.get('type'));
        Assert.areEqual(2, ((List<Object>) doc.get('content')).size());
    }
}
