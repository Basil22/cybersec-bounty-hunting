# Bug Report Template

> **Internal triage draft — not submission-ready.** Manually validate every
> finding and include a working PoC before submitting to a bug bounty program.
> Agents never submit to HackerOne or any platform; programs such as Anthropic
> and Shopify reject AI-generated or auto-scanner-only reports and require manual
> validation plus a working PoC.

Lifecycle: `lead → validated → poc_ready → reported` (here `reported` means an
internal draft exists, not submitted). `platform_submitted` stays `null` until a
human submits manually.

```markdown
# [VULNERABILITY TITLE]

**Program:** [Program Name on HackerOne/Bugcrowd]
**Target:** [affected domain/URL]
**Lifecycle Status:** [lead | validated | poc_ready | reported]
**Verified:** [yes | no — manual validation required]
**Severity:** [Critical | High | Medium | Low | Informational]
**CVSS v3.1:** [score] ([vector])
**CWE:** CWE-[number] — [name]
**Discovery Date:** [YYYY-MM-DD]
**Validator / Validated At:** [name / ISO timestamp, if validated]

---

## Summary

[2-3 sentence executive summary of the vulnerability]

## Description

[Detailed technical description of the vulnerability.
What is it? How does it work? Where does it occur?]

## Steps to Reproduce

1. [Step 1 — exact action]
2. [Step 2 — exact action]
3. [Step 3 — exact action]
4. [Expected result vs actual result]

### Example Request
```
GET /path?param=value HTTP/1.1
Host: target.com
X-HackerOne-Handle: [handle]
Cookie: [redacted]

HTTP/1.1 200 OK
Content-Type: text/html
...
[relevant response body]
```

## Impact

[What an attacker can accomplish. Be realistic and specific. Do not exaggerate.]

## Evidence

[Exact approved curl/request/response output, screenshots, tool output.
Redact secrets/tokens; unverified scanner hits must be labeled as unverified.]

## Proof of Concept

[Only if recorded and approved by the human/validator; otherwise state
"Not yet available — manual validation and PoC required."]

## Recommendation

[Specific mitigation steps. Reference frameworks/standards if applicable.]

## References

- [CVE-XXXX-XXXXX](https://nvd.nist.gov/vuln/detail/CVE-XXXX-XXXXX)
- [OWASP Reference](https://owasp.org/...)
- [CWE-XX: Name](https://cwe.mitre.org/data/definitions/XX.html)

---

**Prepared by:** [Agent role / handle]
**Report Date:** [YYYY-MM-DD]
**Platform Submitted:** null (human submits manually)
```
