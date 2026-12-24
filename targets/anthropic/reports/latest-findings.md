# Bug Bounty Report — anthropic.com

**Target:** anthropic.com (and subdomains)
**Program:** Anthropic Bug Bounty
**Platform:** HackerOne
**Date:** 2026-06-21

> **Internal triage draft — not submission-ready.**
> Automated findings are unverified. Many programs (including Anthropic's) reject AI-generated
> or auto-scanner reports; manually validate every finding and include a working PoC before submitting.

---

## Summary

- **Medium:** 2
- **Low:** 1
- **Info:** 2
- **Source:** `vulns-2026-06-21.json`

---

## Finding 1: Missing all security headers on pivot.claude.ai

**Severity:** Medium
**CVSS:** 5.3
**URL:** https://pivot.claude.ai
**Marked verified:** yes

### Description

No detailed description provided. Manual validation required.

### Evidence

```text
curl -sI shows only server: Google Frontend, x-powered-by: Express, x-robots-tag: noindex. Missing: HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy. Express/Node.js Office add-in page.
```

### Recommendation

Add security headers via Express middleware (helmet.js) or Google Cloud Load Balancer.

---

## Finding 2: Missing all security headers on website.anthropic.com

**Severity:** Medium
**CVSS:** 5.3
**URL:** https://website.anthropic.com
**Marked verified:** yes

### Description

No detailed description provided. Manual validation required.

### Evidence

```text
curl -sI shows only server: cloudflare and caching headers. Missing: HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy. Webflow-hosted marketing site.
```

### Recommendation

Add HSTS, CSP, X-Frame-Options, X-Content-Type-Options headers via Cloudflare Transform Rules or Webflow custom code.

---

## Finding 3: Missing security headers on api.anthropic.com

**Severity:** Low
**CVSS:** 3.1
**URL:** https://api.anthropic.com
**Marked verified:** yes

### Description

No detailed description provided. Manual validation required.

### Evidence

```text
curl -sI shows CSP present (frame-ancestors 'none') but missing HSTS, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy.
```

### Recommendation

Add HSTS and other security headers to API responses.

---

## Finding 4: Persistent 502 error on api-backend-frontend.n.anthropic.com

**Severity:** Info
**CVSS:** 0.0
**URL:** https://api-backend-frontend.n.anthropic.com
**Marked verified:** yes

### Description

No detailed description provided. Manual validation required.

### Evidence

```text
Returns 502 Bad Gateway. Persistent since at least 2026-05-30.
```

### Recommendation

Investigate backend service health.

---

## Finding 5: Persistent 525 error on api.console.anthropic.com

**Severity:** Info
**CVSS:** 0.0
**URL:** https://api.console.anthropic.com
**Marked verified:** yes

### Description

No detailed description provided. Manual validation required.

### Evidence

```text
Returns Cloudflare 525 (SSL handshake error). Persistent since at least 2026-05-30. Likely internal service not configured for external access.
```

### Recommendation

Investigate if this service should be externally accessible.
