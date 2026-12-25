# Finding Template (JSON)

> Structured finding schema consumed by `run-reporter.sh` from
> `~/bugbounty/targets/<target>/vulns/vulns-<date>.json`.
>
> Lifecycle: `lead → validated → poc_ready → reported`
>
> - `lead`: candidate from recon/analyzer/monitor; `verified: false`.
> - `validated`: manually reproduced by Finding Validator/human after approval;
>   `verified: true`; evidence recorded; no working PoC yet.
> - `poc_ready`: validated plus an approved, minimal, non-destructive working PoC.
> - `reported`: internal triage draft generated for human review. This does
>   **not** mean submitted to HackerOne; `platform_submitted` stays `null` until
>   a human submits manually.
>
> Set `verified: true` only after approved manual reproduction; unverified
> automated hits belong in the report as `lead` / needs verification and are not
> submission-ready. Agents never submit; many programs (including Anthropic and
> Shopify) require manual validation + a working PoC and reject
> AI-generated/auto-scanner reports.

```json
{
  "id": "FIND-001",
  "status": "lead",
  "title": "Descriptive vulnerability title",
  "severity": "High",
  "cvss": 7.5,
  "cvss_vector": "CVSS:3.1/AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:N/A:N",
  "cwe": "CWE-200",
  "cwe_url": "https://cwe.mitre.org/data/definitions/200.html",
  "target": "example.com",
  "url": "https://example.com/vulnerable-endpoint",
  "parameter": "q",
  "method": "GET",
  "type": "information-disclosure",
  "verified": false,
  "validator": null,
  "validated_at": null,
  "evidence": {
    "description": "Exact curl/request output recorded during approved testing",
    "curl_command": "curl -s 'https://example.com/endpoint'",
    "response_snippet": "[truncated actual response]",
    "tool": "nuclei",
    "tool_output": "[relevant nuclei finding]"
  },
  "poc": {
    "approved_by": null,
    "summary": "",
    "steps": [],
    "evidence": ""
  },
  "description": "The application at https://example.com/endpoint exposes sensitive information without authentication. Replace this example with verified details.",
  "impact": "An unauthenticated attacker can obtain ... Be realistic and do not exaggerate.",
  "recommendation": "Specific remediation steps. Remove debug endpoints from production and require authentication on sensitive routes.",
  "steps_to_reproduce": [
    "Send GET request to https://example.com/endpoint",
    "Observe the recorded response",
    "No authentication required"
  ],
  "references": [
    "https://cwe.mitre.org/data/definitions/200.html",
    "https://owasp.org/www-project-top-ten/2017/A3_2017-Sensitive_Data_Exposure"
  ],
  "discovered_by": "vuln-analyzer",
  "discovery_date": "YYYY-MM-DD",
  "report_generated": false,
  "platform_submitted": null,
  "submitted_by": null,
  "bounty_awarded": null
}
```

## Required Fields by State

| Field | `lead` | `validated` | `poc_ready` | `reported` |
|-------|--------|-------------|-------------|------------|
| `status` | `lead` | `validated` | `poc_ready` | `reported` |
| `verified` | `false` | `true` | `true` | `true` |
| `evidence` + tool output | required | required | required | required |
| `steps_to_reproduce` | optional/draft | required (exact repro) | required | required |
| `validator` + `validated_at` | null | required | required | required |
| `poc` summary/steps/evidence + `approved_by` | empty | optional | required | required |
| `report_generated` | `false` | `false` | `false` | `true` |
| `platform_submitted` | `null` | `null` | `null` | `null` (human only) |

## Rules

- Never fabricate evidence, responses, or PoC output.
- Keep secrets/tokens redacted; do not retain more data than needed.
- Each approved probe/PoC must respect scope (`scope-domains.txt`) and the
  program's manual-validation + working-PoC requirements.
- No agent may submit or call platform APIs. The human owns final validation
  judgment, PoC approval, and HackerOne submission.
