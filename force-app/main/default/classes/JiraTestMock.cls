/**
 * JiraTestMock
 *
 * Fake Jira API for unit tests. Answers by HTTP method and path,
 * and records every request it receives.
 */
@IsTest
public class JiraTestMock implements HttpCalloutMock {

    public List<HttpRequest> requests = new List<HttpRequest>();
    public Integer statusCode = 201;
    public String issueKey = 'SUP-1';
    public String statusName = 'In Progress';

    public HttpResponse respond(HttpRequest request) {
        requests.add(request);
        HttpResponse response = new HttpResponse();
        response.setHeader('Content-Type', 'application/json');

        if (statusCode >= 300) {
            response.setStatusCode(statusCode);
            response.setBody('{"errorMessages":["Something went wrong"]}');
            return response;
        }

        String endpoint = request.getEndpoint();
        if (request.getMethod() == 'GET') {
            response.setStatusCode(200);
            response.setBody('{"key":"' + issueKey + '","fields":{"status":{"name":"' + statusName + '"}}}');
        } else if (endpoint.endsWith('/comment')) {
            response.setStatusCode(201);
            response.setBody('{"id":"10001"}');
        } else {
            response.setStatusCode(201);
            response.setBody('{"id":"10000","key":"' + issueKey + '"}');
        }
        return response;
    }
}
