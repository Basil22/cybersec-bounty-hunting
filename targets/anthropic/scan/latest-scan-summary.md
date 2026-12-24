# Vuln Scan Summary — Anthropic
Date: 2026-06-21

## Stats
- Live hosts scanned: 57 (12 key targets probed in detail)
- CVE findings (nuclei): 0
- Exposure findings (nuclei): 0
- Misconfiguration findings (nuclei): 0
- Takeover findings (nuclei): 0
- Manual check findings: 2 real findings (missing security headers on new hosts)
- New hosts since last scan (2026-05-30): website.anthropic.com, brand.anthropic.com, pivot.claude.ai, billing.anthropic.com

## Findings

### 1. Missing Security Headers — website.anthropic.com (Medium severity)
- **URL**: https://website.anthropic.com
- **Missing**: HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy
- **Evidence**: Full header scan shows only `server: cloudflare` and caching headers. No security headers present.
- **Context**: Webflow-hosted marketing/brand site (duplicate of www.anthropic.com content). Low attack surface but missing all security headers.
- **Recommendation**: Add HSTS, CSP, X-Frame-Options, X-Content-Type-Options headers via Cloudflare Transform Rules or Webflow custom code.
- **Severity**: Medium — missing headers on a public-facing site, but low sensitivity content

### 2. Missing Security Headers — pivot.claude.ai (Medium severity)
- **URL**: https://pivot.claude.ai
- **Missing**: HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy
- **Evidence**: Header scan shows only `server: Google Frontend`, `x-powered-by: Express`, `x-robots-tag: noindex, nofollow`. No security headers.
- **Context**: "Claude in Microsoft Office" add-in landing page. Express/Node.js on Google Cloud. Has `noindex, nofollow` which limits exposure.
- **Recommendation**: Add security headers via Express middleware (helmet.js) or Google Cloud Load Balancer.
- **Severity**: Medium — missing headers but limited attack surface (Office add-in page)

### 3. Missing Security Headers — api.anthropic.com (Low severity)
- **URL**: https://api.anthropic.com
- **Missing**: HSTS, X-Frame-Options, X-Content-Type-Options, Referrer-Policy, Permissions-Policy
- **Present**: CSP (frame-ancestors 'none')
- **Evidence**: `curl -sI https://api.anthropic.com` shows only `server: cloudflare` and `content-security-policy: default-src 'none'; frame-ancestors 'none'`
- **Context**: API endpoint — returns 404 on root, requires authentication for API calls. CSP present but missing other headers.
- **Severity**: Low — API endpoint with limited browser-based attack surface

### 4. Persistent 525 Error — api.console.anthropic.com (Info)
- **URL**: https://api.console.anthropic.com
- **Status**: 525 (Cloudflare SSL handshake error) — same as 2026-05-30 scan
- **Context**: Persistent since last scan. Likely internal service not properly configured for external access.
- **Severity**: Informational — no evidence of exploitation risk

### 5. Persistent 502 Error — api-backend-frontend.n.anthropic.com (Info)
- **URL**: https://api-backend-frontend.n.anthropic.com
- **Status**: 502 (Bad Gateway) — same as 2026-05-30 scan
- **Context**: Persistent since last scan. Internal backend service.
- **Severity**: Informational — no evidence of exploitation risk

## Comparison with Previous Scan (2026-05-30)

### Unchanged
- CVE findings: 0 (both scans)
- Exposed sensitive endpoints: None found (both scans)
- api.console.anthropic.com 525: Persistent
- api-backend-frontend.n.anthropic.com 502: Persistent
- All tested paths on claude.ai, console.anthropic.com, docs.anthropic.com, support.anthropic.com properly protected

### New This Scan
- website.anthropic.com: New live host, missing all security headers
- pivot.claude.ai: New live host, missing all security headers
- brand.anthropic.com: New live host (405 on GET, proper headers)
- billing.anthropic.com: New live host (204, has HSTS)

### Changed
- claude.ai: Now has CSP header (was missing in previous scan) — improvement
- www.anthropic.com: HSTS max-age increased from unspecified to 3600

## Security Header Comparison Table

| Host | HSTS | CSP | X-Frame | X-Content-Type | Referrer | Permissions |
|------|------|-----|---------|----------------|----------|-------------|
| claude.ai | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ |
| www.claude.ai | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ |
| api.anthropic.com | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ |
| console.anthropic.com | ✅ | ✅ | ✅ | ✅ | ❌ | ❌ |
| docs.anthropic.com | ✅ | ❌ | ❌ | ✅ | ❌ | ❌ |
| support.anthropic.com | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ |
| www.anthropic.com | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ |
| alignment.anthropic.com | ✅ | ✅ | ❌ | ✅ | ✅ | ❌ |
| trust.anthropic.com | ✅ | ✅ | ✅ | ✅ | ❌ | ✅ |
| **website.anthropic.com** | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| brand.anthropic.com | ✅ | ✅ | ❌ | ✅ | ✅ | ✅ |
| **pivot.claude.ai** | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |

## Assessed Severity
- **Overall: Low** — No critical or high findings
- 2 Medium findings (missing security headers on new hosts)
- 2 Informational findings (persistent errors)
- 0 Critical, 0 High
- Anthropic maintains strong security posture overall
- All sensitive endpoints properly protected by Cloudflare/redirects/auth
- No exposed configs, secrets, or vulnerable services detected

## Recommendations for Manual Testing
1. Authentication flow on console.anthropic.com — test for auth bypass, OAuth issues
2. API endpoints on api.anthropic.com — test for rate limiting, injection (requires valid API key)
3. Chat functionality on claude.ai — test for XSS, IDOR (requires login)
4. Payment/upgrade flow — test for logic flaws (requires login)
5. Monitor api.console.anthropic.com 525 — persistent for 3+ weeks
