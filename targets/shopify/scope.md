# Shopify — HackerOne Bug Bounty Target

## Program
- HackerOne: https://hackerone.com/shopify
- Program policy (single reference): https://bugbounty.shopify.com/policy.md
- Scope snapshot used here: 2026-11-11 (live scope page remains authoritative)
- Max bounty: **$200,000** for a Critical vulnerability
- Reward bands: Low $500–$1K, Medium $1.3K–$10K, High $17K–$85K,
  Critical $90K–$200K (see policy rewards table / calculator)
- Platform standards: Fully compliant; Gold Standard Safe Harbor
- Signal requirement: 1.0+ past-year signal (trial reports allowed below it)

## Mandatory Rules (read before any testing)

1. **Only test stores you created** using your HackerOne
   `YOURHANDLE@wearehackerone.com` registered email. Use your own development
   store created via https://partners.shopify.com/ (not a live merchant store).
2. **Do not attempt to access or interact with stores you did not create.**
   Testing against live merchants is prohibited and can lead to N/A or a ban.
3. **Do not contact Shopify Support or chatbots about the program/scope/
   validation/updates.** Testing vulnerabilities against support staff is also
   prohibited.
4. **No DDOS, no destructive testing, no data destruction, no persistence.**
   DoS is generally not accepted; only very narrow single-request total-service
   disruption criteria could qualify, never DDoS. For this workspace we default
   to **no availability testing at all** unless the human explicitly approves a
   narrowly-scoped, non-destructive plan.
5. **Report manually through HackerOne only.** No agent may submit a report,
   call HackerOne APIs, or create a report. Human owns validation judgment,
   PoC approval, and submission.
6. **Every report needs a functional PoC and real security impact.** Reports
   without impact are closed N/A. AI-generated/auto-scanner-only reports are
   not acceptable; manually reproduce and document your own PoC.
7. **Pre-account hijacking** requires controlling an account with victim data
   or meaningful impact; blocking signup alone is not eligible.
8. **Leaked credentials:** only report per HackerOne leaked-credential guidance;
   do not exercise the credentials beyond authenticating and immediately
   deauthenticating. Do not split bulk finds.

## In-Scope Assets (from policy scope table, snapshot 2026-11-11)

| Asset | Type | Environment | Max severity | Bounty |
|-------|------|-------------|--------------|--------|
| your-store.myshopify.com | Domain | Core | Critical | Eligible |
| shopify.plus | Domain | Core | Critical | Eligible |
| Shopify Mobile Applications | Other | Non-core | Critical | Eligible |
| shop.app | Domain | Core | Critical | Eligible |
| shop.com | Domain | Core | Critical | Eligible |
| partners.shopify.com | Domain | Core | Critical | Eligible |
| admin.shopify.com | Domain | Core | Critical | Eligible |
| accounts.shopify.com | Domain | Core | Critical | Eligible |
| Sidekick | Other | Core | Critical | Eligible |
| *.shopifycs.com | Wildcard | Non-core | Critical | Eligible |
| *.pci.shopifyinc.com | Wildcard | Core | Critical | Eligible |
| arrive-server.shopifycloud.com | Domain | Core | Critical | Eligible |
| shopifyinbox.com | Domain | Non-core | Medium | Eligible |
| help.shop.app | Domain | Non-core | Medium | Eligible |
| Shopify Third Party Store | Other | Non-core | Medium | Ineligible |
| Shopify Third Party Apps | Other | Non-core | Medium | Ineligible |
| Shopify Developed Apps | Other | Non-core | Medium | Eligible |
| Shop Minis | Other | Non-core | Medium | Eligible |
| https://github.com/Shopify/* | Source code | Non-core | Medium | Eligible |
| *.shopifykloud.com | Wildcard | Non-core | Medium | Eligible |
| *.shopifycloud.com | Wildcard | Non-core | Medium | Eligible |
| *.shopifysvc.com | Wildcard | Non-core | Medium | Eligible |
| *.shopify.io | Wildcard | Non-core | Medium | Eligible |
| *.shopify.com | Wildcard | Non-core | Medium | Eligible |

Notes:
- `your-store.myshopify.com`: only your own dev store (add exact host to
  `scope-domains.txt` after creation). Never scan other merchants' stores.
- `*.shopifycloud.com`, `*.shopifysvc.com`, `*.shopify.io`, `*.shopifykloud.com`
  can include developer test or third-party apps that are **not in scope**.
  If a discovered host looks like a test/third-party app, stop and ask the
  human before active testing; emailing bugbounty@shopify.com is a human step.
- `github.com/Shopify/*` public repos are eligible for source review; this is
  outside the HTTP runner allowlist and must be reviewed manually.
- Mobile apps, Sidekick, Shop Minis, and Shopify-developed apps are manual
  targets (not covered by DNS scripts).
- Reports on `*.shopify.com` are reviewed case-by-case; third-party services
  without demonstrated impact on `.myshopify.com` users are likely ineligible.

## Out of Scope (from policy)

- supplier-portal.shopifycloud.com (and related invoices/factures hosts:
  invoices.shopify.io, factures.shopify.io, invoices.shopify.cn,
  invoices.shopify.de, invoices.shopify.fr, invoices.shopify.jp)
- livechat.shopify.com (do not contact support; support responses not binding)
- community.shopify.dev and community.shopify.com (third-party services)
- cdn.shopify.com (merchant CDN uploads are intended; arbitrary upload / CDN
  stored XSS / CDN data disclosure ineligible)
- *.email.shopify.com (third party)
- shopify.photo, shopifypartnerships.com, shopifyevents.com (third party)
- Third-party apps (report to developer; Shopify pays $0/Informative)
- Out-of-scope wildcard notes: devdegree.shopifycloud.com,
  vendorvoice.shopifycloud.com, nsolid-test-console.shopifycloud.com and
  similar dev/test apps

## Known Issues / Explicitly Ineligible (highlights)

### XSS out of scope
- XSS in storefront when a store staff member inserts JS in their own store
  (including *.shopifypreview.com)
- XSS via iframes in storefront displayed in admin (e.g. Theme Editor)
- Legacy Rich Text Editor XSS in Blogs/Pages admin
- XSS in checkout when a staff member inserts JS in their own store
- XSS requiring full control of an HTTP header (Referer, Host, etc.)
- XSS requiring browser devtools / self-XSS (unless <=2 steps with reasonable
  attack scenario)

### CSRF out of scope
- CSRF modifying cart; CSRF login/logout (unless chained with another vuln)

### Other ineligible
- Distributed Denial of Service (no DDoS; no availability testing by default)
- Open redirect (unless chained to demonstrate impact)
- HTML injection (unless chained)
- SSRF where only a simple HTTP/DNS interaction is shown (often Informative/N/A)
- Race condition unless exploitable for sensitive info/impact; paid-feature
  bypass-only races ineligible
- Social engineering / phishing / contacting support
- GraphQL introspection (intentionally exposed; use it as a resource)
- Password complexity reports
- Staff permission behavior outside documented sensitive categories:
  valid = escalation to Manage Settings / Manage Payment Settings / Themes,
  direct financial impact, or unauthorized Buyer PII. Documented order-access
  buyer fields are intentional.
- CVV validation, B2B restrictions, invite-email mismatch, etc.
- Core Ineligible Findings (HackerOne guidance) and other known issues listed
  in policy (Stocky, Order Printer template sanitization, mobile/POS list,
  password reset, email verification, domain verification, opening-soon
  password, user enumeration, etc.)
- Storefront MCP/UCP endpoints on password-protected dev stores and client
  transfer stores not yet transferred (password-protected paid stores remain
  in scope)
- GraphQL alias/directive overloading only eligible if it meets narrow DoS
  criteria (we do not test DoS)
- Archived/forked `github.com/Shopify` repos are not eligible; active public
  repos are.

## Good Hunting Grounds (high signal, within rules)
1. **Your own development store**:
   - Admin permissions / privilege boundaries (Manage Settings, Payment
     Settings, Themes; financial impact; Buyer PII)
   - Sidekick permission/trust boundary issues and prompt-injection-esque
     behavior with concrete security impact
   - Checkout/storefront functionality on your own store only
   - Apps / OAuth scopes / API clients on your own dev store
   - Storefront MCP/UCP on password-protected paid store (not dev-store
     password-protected; program excludes those)
2. **Core Shopify-owned web assets** (`accounts.shopify.com`,
   `admin.shopify.com`, `partners.shopify.com`, `shop.app`, `shop.com`,
   `shopify.plus`):
   - Authentication / account takeover / pre-account hijacking with real
     account control impact
   - IDOR with unpredictable identifiers + sensitive data/impact (explain
     identifier predictability and access)
   - Access control / tenant isolation, SSRF with internal access or proven
     impact (not just HTTP/DNS callback), server-side bugs
   - Business logic / payment/integrity issues with direct financial impact
   - XSS only where not in the excluded list (e.g. admin/account context with
     meaningful impact, not self-XSS)
3. **Wildcard assets**: newly exposed subdomains, dangling DNS/takeovers
   ($50/$500 precedent), exposed debug/config endpoints, leaked secrets,
   old/deprecated services; always check whether a host is a dev/test or
   third-party service first.
4. **GitHub `Shopify/*`** (non-core, medium cap): static analysis of public
   repos for secrets, authz flaws, supply-chain issues; report manually with
   concrete impact and working PoC.
5. **Leaked credentials/secrets** (precedents $0–$10K): report to program per
   guidance; do not validate beyond auth + immediate logout; never split.

## Automation Scope Allowlist (Mandatory)

The runner scripts use `scope-domains.txt` (this directory; runtime
`~/bugbounty/targets/shopify/scope-domains.txt`) via `scope-guard.sh`:
- `*.shopify.com` is allowlisted as subdomains-only, so `www.shopify.com` and
  `admin.shopify.com` are in scope while apex `shopify.com` is not.
- Exact hosts (`=shop.app`, `=shop.com`, `=shopify.plus`, etc.) and wildcard
  assets are explicitly listed from the policy table.
- Program exclusions and out-of-scope hosts are denied in the allowlist
  (`!livechat.shopify.com`, `!cdn.shopify.com`, `!email.shopify.com`,
  `!community.shopify.com`, `!supplier-portal.shopifycloud.com`,
  `!invoices.shopify.io`, `!factures.shopify.io`, etc.).
- Never bypass the guard, never broaden `scope-domains.txt`, and never add
  `*.myshopify.com` or another merchant's store. Add only your own dev store
  exact host after creating it with your HackerOne email.
- **Own development store allowlisted:** `basil022-research.myshopify.com` was
  created through `partners.shopify.com` using the HackerOne
  `basil022@wearehackerone.com` email and confirmed by its owner on
  2026-12-27. It is allowlisted as an exact host only
  (`=basil022-research.myshopify.com`); subdomains and all other
  `*.myshopify.com` hosts remain out of scope.
- **Current blocker for authenticated testing:** an authenticated test
  account/session for that dev store and explicit approval of the store test
  plan. Until provided, only the already-approved public-resource recon and
  passive checks can run.

## Finding & Submission Rules

- Lifecycle in `vulns/vulns-<date>.json`:
  `lead → validated → poc_ready → reported` (`reported` = internal triage
  draft, not submitted).
- Only Finding Validator (after approved reproduction/PoC) or human moves
  `lead → validated`/`poc_ready`; Report Writer drafts internal reports.
- **No agent may submit to HackerOne or any platform.** `platform_submitted`
  stays `null` until a human submits manually.
- Human submission requirements: HackerOne account using
  `@wearehackerone.com` email (for Shopify account creation), manual
  validation + working PoC, clear impact. Add `X-HackerOne-Handle: <handle>`
  header when a program/request requires it.
- First reporter wins for duplicates; one issue per report unless chained.

## Bounty Notes
- Most reports scored with Shopify's Bug Bounty Severity Calculator; scores
  >=3 use calculator; <3 = $500 (when triaged). Non-core assets use Low
  Confidentiality/Integrity/Availability modifiers.
- Precedents: permission issues $500–$1K, pre-account hijacking $500–$1K,
  single-store availability $500, dangling DNS/takeover $50/$500, third-party
  systems $100/$500, leaked Shopify credentials/secrets $0–$10K.
- Discretionary bonus up to $5K; campaigns vary.
- Average time to first response ~3d20h, triage ~3w3d, bounty ~1w6d; be
  careful and complete to reduce duplicate/N/A risk.
