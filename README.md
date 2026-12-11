# Salesforce ↔ Jira Integration

Escalate Salesforce Cases to **Jira Cloud** and keep the Jira status visible on the Case, with clean, tested Apex and no credentials in code.

Included:

- **`JiraService`**: a small client for the Jira Cloud REST API v3: create issues, add comments, read status. Converts plain text to Atlassian Document Format automatically.
- **`CreateJiraIssueAction`**: invocable action *Create Jira Issue from Case* for **Flow Builder** and **Agentforce**. Creates the issue with the Case details and a link back to Salesforce, then saves the issue key on the Case. It won't create a duplicate for a Case that is already linked.
- **`JiraStatusSyncJob`**: scheduled job that updates the Jira status on open Cases.
- **Case fields** `Jira_Issue_Key__c` and `Jira_Status__c`, and the **`Jira_Integration`** permission set.
- **Unit tests** with a mocked Jira API.

## How it works

```
Case ──► Flow / Agentforce ──► CreateJiraIssueAction ──► JiraService ──► Named Credential "Jira" ──► your-site.atlassian.net
  ▲                                                                                                        │
  └──── Jira_Issue_Key__c, Jira_Status__c ◄──────────── JiraStatusSyncJob (hourly) ◄──────────────────────┘
```

## Setup

### 1. Deploy and assign the permission set

```bash
sf org login web --alias my-org
sf project deploy start --target-org my-org
sf org assign permset --name Jira_Integration --target-org my-org
```

Add the **Jira Issue Key** and **Jira Status** fields to your Case page layout.

### 2. Create a Jira API token

In Jira: profile picture → **Manage account** → **Security** → **API tokens** → **Create API token**. Use the account of an integration user rather than a personal one.

### 3. External Credential

Setup → **Named Credentials** → **External Credentials** → **New**: label/name `Jira`, authentication protocol **Custom**.

1. **Principals** → **New**: name `JiraUser`, type *Named Principal*, with two authentication parameters: `Username` = the Jira account email, `Password` = the API token.
2. **Custom Headers** → **New**: name `Authorization`, value:
   ```
   {!'Basic ' & BASE64ENCODE(BLOB($Credential.Jira.Username & ':' & $Credential.Jira.Password))}
   ```

### 4. Named Credential

Setup → **Named Credentials** → **New**: label/name `Jira`, URL `https://your-site.atlassian.net`, External Credential `Jira`, **Generate Authorization Header** unchecked, **Allow Formulas in HTTP Header** checked.

### 5. Principal access

In the `Jira_Integration` permission set (or another one), open **External Credential Principal Access** and add `Jira - JiraUser`.

### 6. Schedule the status sync

Run once in **Developer Console → Execute Anonymous**:

```apex
System.schedule('Jira status sync', '0 0 * * * ?', new JiraStatusSyncJob());
```

This checks up to 90 open linked Cases every hour.

## Usage

**Flow:** add an **Action** → *Create Jira Issue from Case* → pass the Case Id and your project key (for example `SUP`). Use the **Jira issue key** output to show a confirmation.

**Agentforce:** Agentforce Builder → **New Agent Action** → reference type **Apex** → *Create Jira Issue from Case*. Add it to a topic such as "Escalate to engineering".

**Apex:**

```apex
String key = JiraService.createIssue('SUP', 'Bug', 'Export fails', 'CSV export times out every night.');
JiraService.addComment(key, 'Customer confirmed the workaround.');
String status = JiraService.getIssueStatus(key);
```

## Run the tests

```bash
sf apex run test --class-names JiraIntegrationTest --result-format human --target-org my-org
```

## Notes

- One Jira call per Case. Salesforce allows 100 callouts per transaction, which is why the sync job handles 90 Cases per run.
- For real-time updates from Jira to Salesforce, add a Jira webhook that calls an Apex REST endpoint or Platform Event. Scheduled sync is simpler and needs no public endpoint.

## License

MIT. See [LICENSE](LICENSE).

---

Built by **[Secret Agent 24](https://secretagent24.com)**: Salesforce consulting, integrations and AI.

*Salesforce and Agentforce are trademarks of Salesforce, Inc. Jira is a trademark of Atlassian. This project is independent and not affiliated with either company.*
