/**
 * JiraService
 *
 * Small client for the Jira Cloud REST API (v3).
 * Authentication is handled by a Named Credential ("Jira"); no credentials in code.
 *
 *   String key = JiraService.createIssue('SUP', 'Task', 'Login error', 'Details...');
 *   JiraService.addComment(key, 'Customer confirmed the fix.');
 *   String status = JiraService.getIssueStatus(key);
 */
public with sharing class JiraService {

    public class JiraException extends Exception {}

    @TestVisible
    private static final String BASE = 'callout:Jira/rest/api/3';
    private static final Integer TIMEOUT_MS = 60000;

    /**
     * Creates an issue and returns its key, for example "SUP-123".
     */
    public static String createIssue(String projectKey, String issueType, String summary, String description) {
        if (String.isBlank(projectKey) || String.isBlank(summary)) {
            throw new JiraException('Project key and summary are required.');
        }
        Map<String, Object> fields = new Map<String, Object>{
            'project' => new Map<String, Object>{ 'key' => projectKey },
            'issuetype' => new Map<String, Object>{ 'name' => String.isBlank(issueType) ? 'Task' : issueType },
            'summary' => summary.left(255)
        };
        if (String.isNotBlank(description)) {
            fields.put('description', toAdf(description));
        }

        HttpResponse response = send('POST', '/issue', new Map<String, Object>{ 'fields' => fields });
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        return (String) parsed.get('key');
    }

    /**
     * Adds a comment to an existing issue.
     */
    public static void addComment(String issueKey, String text) {
        if (String.isBlank(issueKey) || String.isBlank(text)) {
            throw new JiraException('Issue key and comment text are required.');
        }
        send('POST', '/issue/' + EncodingUtil.urlEncode(issueKey, 'UTF-8') + '/comment',
            new Map<String, Object>{ 'body' => toAdf(text) });
    }

    /**
     * Returns the status name of an issue, for example "In Progress".
     */
    public static String getIssueStatus(String issueKey) {
        HttpResponse response = send('GET',
            '/issue/' + EncodingUtil.urlEncode(issueKey, 'UTF-8') + '?fields=status', null);
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        Map<String, Object> fields = (Map<String, Object>) parsed.get('fields');
        Map<String, Object> status = fields == null ? null : (Map<String, Object>) fields.get('status');
        return status == null ? null : (String) status.get('name');
    }

    /**
     * Converts plain text into Atlassian Document Format (one paragraph per non-empty line),
     * which Jira API v3 requires for descriptions and comments.
     */
    @TestVisible
    private static Map<String, Object> toAdf(String text) {
        List<Object> paragraphs = new List<Object>();
        for (String line : text.split('\n')) {
            if (String.isBlank(line)) {
                continue;
            }
            paragraphs.add(new Map<String, Object>{
                'type' => 'paragraph',
                'content' => new List<Object>{
                    new Map<String, Object>{ 'type' => 'text', 'text' => line.trim() }
                }
            });
        }
        return new Map<String, Object>{ 'type' => 'doc', 'version' => 1, 'content' => paragraphs };
    }

    private static HttpResponse send(String method, String path, Map<String, Object> body) {
        HttpRequest request = new HttpRequest();
        request.setEndpoint(BASE + path);
        request.setMethod(method);
        request.setHeader('Accept', 'application/json');
        request.setTimeout(TIMEOUT_MS);
        if (body != null) {
            request.setHeader('Content-Type', 'application/json');
            request.setBody(JSON.serialize(body));
        }

        HttpResponse response = new Http().send(request);
        Integer code = response.getStatusCode();
        if (code < 200 || code >= 300) {
            throw new JiraException('Jira API returned ' + code + ': ' + response.getBody().left(500));
        }
        return response;
    }
}
