# KQL queries for the Infra team

Use this when the evidence lives in Application Insights (or a Log Analytics workspace) that the user can't open. The Infra team runs the queries and sends back the results, so make them easy to run and easy to read.

## What to send

1. **Target:** which resource to open (the Application Insights instance of which Function App or App Service, in which environment), and the operation name (for Azure Functions, the function name).
2. **Time windows:** a table of each occurrence in WIB and UTC. KQL works in UTC (WIB minus 7 hours). Start each window 10 to 15 minutes before the reported time and end it 10 minutes after: an error shown on a timeout appears after the call started, and people round the times they report.
3. **Queries, mandatory first.** Number them Q1, Q2, … and say which ones are mandatory.
4. **How to read the results:** for each query, map each possible result to what it means. Without this, the answer comes back as a screenshot nobody can interpret.
5. **Settings checklist:** which App Settings to check, asking only whether each exists and which host it points to. Never ask for key values.

Put this on one page (document or private page) the user can share, and paste Q1 in the chat as well so it can be sent right away.

## Query patterns

Replace `<op>` with the operation or function name, and every `YYYY-MM-DDThh:mm:ssZ` with a UTC time. The placeholders are deliberately invalid, so a query that wasn't filled in fails instead of searching the wrong window.

**Q1: Did the call arrive, and how did it end?** Usually mandatory.

```kusto
let w1s = datetime(YYYY-MM-DDThh:mm:ssZ); let w1e = datetime(YYYY-MM-DDThh:mm:ssZ);
let w2s = datetime(YYYY-MM-DDThh:mm:ssZ); let w2e = datetime(YYYY-MM-DDThh:mm:ssZ);
requests
| where timestamp between (w1s .. w1e) or timestamp between (w2s .. w2e)
| where name == "<op>"
| project timestamp, resultCode, success, duration_s = round(duration / 1000.0, 1),
          operation_Id, cloud_RoleInstance, itemCount
| order by timestamp asc
```

**Q2: What happened inside those calls?** Logs and exceptions for the operation IDs from Q1.

```kusto
let ops = requests
| where timestamp between (datetime(YYYY-MM-DDThh:mm:ssZ) .. datetime(YYYY-MM-DDThh:mm:ssZ))
| where name == "<op>"
| project operation_Id;
union traces, exceptions
| where operation_Id in (ops)
| project timestamp, itemType, severityLevel, message, type, outerMessage, operation_Id
| order by timestamp asc
```

**Q3: Outgoing calls** (to a queue, Event Grid, another API, a database).

```kusto
let ops = requests
| where timestamp between (datetime(YYYY-MM-DDThh:mm:ssZ) .. datetime(YYYY-MM-DDThh:mm:ssZ))
| where name == "<op>"
| project operation_Id;
dependencies
| where operation_Id in (ops)
| project timestamp, type, target, name, resultCode, success, duration_ms = duration
| order by timestamp asc
```

Don't project the `data` column of `dependencies`: it holds the full URL or command, which can include a function key (`code=`) or a SAS signature.

**Q4: Is this new?** Daily history, to see whether failures started on a date (a deploy or a setting change).

```kusto
requests
| where timestamp > ago(90d)
| where name == "<op>"
| summarize calls = sum(itemCount), failed = sumif(itemCount, success == false),
            p95_s = round(percentile(duration, 95) / 1000.0, 1) by day = bin(timestamp, 1d)
| order by day asc
```

**Q5: Intermittent failures: does it depend on the instance?**

```kusto
let since = datetime(YYYY-MM-DDThh:mm:ssZ);   // a day before the first reported failure
requests
| where timestamp >= since
| where name == "<op>"
| summarize calls = sum(itemCount), failed = sumif(itemCount, success == false),
            first = min(timestamp), last = max(timestamp) by cloud_RoleInstance, resultCode
| order by cloud_RoleInstance asc
```

**Q6: Follow one request from the caller.** When the caller also logs to Application Insights, its `operation_Id` links both sides.

```kusto
union requests, dependencies, traces, exceptions
| where operation_Id == "<operation id from the caller>"
| project timestamp, itemType, cloud_RoleName, name, resultCode, success, message
| order by timestamp asc
```

## Reading guide (adapt per case)

| Result | Likely meaning |
|---|---|
| Q1 returns nothing | The call never arrived: wrong URL, key or route in the caller's settings, or blocked on the way. Check the caller's settings and its own logs. |
| Q1 shows 401 or 403 | Authentication or authorization: key, token signing key, or audience mismatch between caller and callee. |
| Q1 shows 500, Q2 has an exception | The callee failed; the exception names the cause. Q3 shows whether a downstream call failed first. |
| Q1 shows 200 | The callee succeeded. The error the user saw comes from the caller side, often a timeout or how it reads the response. |
| Duration near a timeout limit | The caller may have given up while the work completed, so the user sees an error on work that succeeded. |
| Failures cluster on some `cloud_RoleInstance` values (Q5) | Per-instance state: configuration read once at startup, a cache, or a key not yet reloaded. A full restart of every instance, on both sides if both changed, is the usual fix. |
| Q4 shows a clear start date | Look for a deploy, setting change or data change on that date. |

## Sensitive data and retention

- **Log text can hold personal data.** `traces.message` and exception messages often include parts of the payload: names, NIM, emails. Ask Infra to send results as a CSV export rather than screenshots, and run `scripts/Protect-Evidence.ps1` on it before quoting or attaching anything.
- **URLs can hold keys.** Request and dependency URLs may carry `code=` function keys or SAS signatures. The queries above leave those columns out; if Infra adds them, strip the query string.
- **Logs expire.** Telemetry is kept only for the retention period configured on the resource. For an incident more than a few weeks old, send the queries quickly and ask Infra to export the results so they aren't lost.

## Sampling

Application Insights may sample telemetry. `itemCount` greater than 1 means one row stands for several calls, so count with `sum(itemCount)`, as above. Azure Functions can exclude request telemetry from sampling in `host.json` (`logging.applicationInsights.samplingSettings.excludedTypes`); check that file in the repo and tell Infra whether `requests` rows are complete. Traces and exceptions may still be sampled, so a missing log line is weaker evidence than a missing request.
