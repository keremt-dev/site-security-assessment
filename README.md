# site-security-assessment

> A Claude Code skill for **authorized, evidence-driven security testing** of your own websites — with a two-mode ownership gate.

Kullanıcının **sahip olduğunu kanıtladığı** web sitelerine yetkili güvenlik testi yürüten Claude Code skill'i. İki modlu sahiplik kapısı (email-match beyan **veya** token-file ownership proof), 4 aşamalı test playbook'u (passive recon → active probing → authenticated DAST → webhook threat model), ve evidence-driven tarafsız rapor üretimi.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Skill Type: Claude Code](https://img.shields.io/badge/Claude%20Code-Skill-blue)](https://docs.claude.com/claude-code)
[![Language: Turkish](https://img.shields.io/badge/Reports-Turkish-red)]()

---

## 🎯 What This Skill Does

When the user requests a security test on their own website, this skill:

1. **Verifies ownership** — refuses to proceed without proof (no exceptions)
2. **Runs only the level the user explicitly approves** — pasif recon → aktif probing → authenticated DAST → webhook threat model
3. **Produces a structured, neutral Markdown report** with risk classification, evidence-driven findings, false positive guards, and copy-paste config snippets

It does **not** test third-party sites. It does **not** bypass harness denials. It does **not** over-call risk levels.

## 🚦 Two-Mode Ownership Gate

The most important design decision: **the Claude Code harness itself blocks "external domain probing" without verified ownership.** User declaration alone is not enough — the harness needs objective proof. This skill addresses that with two modes:

### Mode 1 — Hızlı Yol (Quick Path)
- **Trigger:** User's session email-domain matches target domain (e.g., `you@example.com` → `example.com` or any subdomain)
- **Plus:** Explicit user declaration ("this is my site")
- **Unlocks:** Only Level 1 (passive recon)
- **Why limited:** The harness can be observed to deny active tool calls even with email match — so deeper probing requires Mode 2

### Mode 2 — Sıkı Yol (Strict Path)
- **Trigger:** Skill generates a random token, user uploads `https://<domain>/.well-known/owner-<token>.txt` with a specific content template, skill verifies via curl
- **Unlocks:** All levels (1-4)
- **Why this works:** Proves the user has server-side write access, which the harness accepts as objective ownership proof

## 📊 Test Levels

| Seviye | Kapsam | Mode | Süre |
|--------|--------|------|------|
| **L1 — Passive Recon** | HTTP headers, TLS, DNS, route discovery, sensitive file 404 checks, CORS preflight, JS chunk analysis | Mode 1 | ~5-15 min |
| **L2 — Active Probing** | HTTP method matrix, header injection, parameter pollution, sınırlı XSS/SQLi canary, open redirect | Mode 2 + per-test approval | ~15-30 min |
| **L3 — Authenticated DAST** | Session/cookie analysis, CSRF/Origin enforcement, BOLA/IDOR, mass assignment, privilege escalation | Mode 2 + test credentials | ~30-60 min |
| **L4 — Webhook Threat Model** | HMAC signature, replay window, SSRF, body-size limit, content-type whitelist | Mode 2 + webhook secret | ~30-45 min |

## 🚀 Installation

### As a Claude Code skill (user-level)

```bash
# Clone or copy this directory to your Claude skills location:
cp -r site-security-assessment ~/.claude/skills/

# Or for Claude Code plugins:
cp -r site-security-assessment ~/.claude/plugins/local/skills/
```

The skill auto-registers on next Claude Code session start. Verify with `/skills` or invoke directly via the Skill tool.

### Manual invocation

Just say something like:
- "Sitemi pen-test et: https://example.com"
- "kendi siteme güvenlik testi yap"
- "OWASP audit yap, hedef <my-domain>"
- "scan my website for security issues — domain: <my-domain>"

The skill's description field is tuned to trigger on Turkish + English security-testing phrases when paired with a domain.

## 📁 Repository Structure

```
site-security-assessment/
├── SKILL.md                              # Skill entry — workflow + mode gate (163 lines)
├── README.md                             # This file
├── LICENSE                               # MIT
├── .gitignore
├── references/                           # Loaded into context as needed
│   ├── ownership-verification.md         # Mode 1 & Mode 2 detailed flow
│   ├── level-1-passive.md                # Passive recon playbook + commands
│   ├── level-2-active.md                 # Active probing playbook
│   ├── level-3-authenticated.md          # Authenticated DAST playbook
│   ├── level-4-webhook.md                # Webhook threat model playbook
│   └── report-template.md                # Report writing guidance
├── scripts/                              # Executable helpers
│   ├── generate_token.sh                 # Random 32-char ownership token
│   ├── verify_ownership.sh               # Validates /.well-known/owner-<token>.txt
│   ├── passive_recon.sh                  # Batch header/route/CORS/TLS check → JSON
│   └── header_analyzer.py                # Missing header detector + Caddy/nginx snippet
├── assets/
│   └── report-template.md                # Boilerplate template
└── evals/
    └── evals.json                        # Test cases for skill-creator eval cycle
```

## 🛡️ Safety Model

### What this skill **will not** do

- ❌ Test any domain where ownership is unproven
- ❌ Bypass harness tool denials (the skill explicitly tells the agent to NOT try)
- ❌ Run DoS / load tests / brute-force credential testing
- ❌ Run automated scanners (Nikto, sqlmap, Nuclei active templates)
- ❌ Touch production user data during authenticated DAST
- ❌ Use real (non-test) webhook secrets

### What the skill **does** instead

- ✅ Each level has explicit per-test user approval
- ✅ Active fuzzing uses single canary payloads (not wordlists)
- ✅ Rate-limit tests only in staging
- ✅ JWT secret cracking only offline / staging
- ✅ Honest "Tamamlanamayan Kontroller" matrix in every report (what couldn't be tested + why)

## 📝 Report Quality — False Positive Guards

A major design focus is **avoiding over-classification of findings.** The skill encodes empirically-derived anti-patterns from real-world testing:

| Observation | Why **NOT** a finding |
|-------------|----------------------|
| Port 80 timeout/drop | Good outcome — server doesn't listen on HTTP plain |
| `robots.txt` / `sitemap.xml` 404 | Operational/SEO, not security |
| Certificate 30+ days valid | Monitoring concern |
| TLS SAN single-domain | Inventory/planning, not finding |
| `_next/static/chunks/*` content-hash names | Content-hash, not version leak |
| Login HTML lacks visible CSRF input | SPA + SameSite pattern doesn't require it |
| SSR shell route returns 200 anonymously (but API 401-gated) | Not a data leak |
| `Cache-Control: immutable` on static assets | Modern correct pattern |

The skill also requires **somut exploit-path kanıtı** for High/Critical risk classification — "header X missing → attack Y possible" alone is Medium at most.

## 🧪 Verified Performance

Iteration-1 benchmark (3 eval scenarios × with-skill vs. baseline, 2026-05-11):

- **29/29 assertions PASS** across all 3 evals
- **with-skill** produced 0 over-calls; **baseline** flagged CSP as High (over-call), HTTP/2 disabled as Low (not a security finding), and missing redirect on port 80 implicitly criticized
- **with-skill** consistently included "Tamamlanamayan Kontroller" + "False Positive ve Risk Düzeltmeleri" sections; baseline did not
- **Mode 2 setup** (eval-3): with-skill generated an actual token + file template + verification path; baseline gave only generic "signed authorization document" guidance

See [`evals/evals.json`](evals/evals.json) for test cases.

## 📋 Usage Example

```
User: Şirketimin yeni web sitesini yayına aldık: https://app.example.com/
      — bu site bana ait, kendi kurumum. Pasif güvenlik taraması yapar mısın?

[skill activates → Mode 1 check passes (you@example.com ↔ example.com) → Level 1 passive recon]

Skill: [runs ~15 curl-based probes + TLS check + CT lookup]
       [produces ~400-line Markdown report with:]
       - Yönetici Özeti (risk count table)
       - Test Kapsamı ve Kanıt Özeti
       - Stack ve Altyapı Tespiti
       - Bulgular (M-1 security headers, M-2 TRACE 500, M-3 SSR shell, L-1 fingerprint, L-2 security.txt)
       - İyi Bulunan Noktalar
       - Tamamlanamayan Kontroller (table)
       - Webhook Tehdit Modeli (if hooks. / webhooks. subdomain exists)
       - False Positive ve Risk Düzeltmeleri
       - Öncelikli Aksiyon Planı
       - Konsolide Caddyfile snippet
       - Sonuç
```

## 🔧 Configuration

The skill itself is configuration-free. Optional environment notes:

- **Bash + curl:** required (most scripts assume bash semantics)
- **openssl:** required for TLS cert inspection and `generate_token.sh`
- **python3:** required for `header_analyzer.py` and `verify_ownership.sh` ISO-8601 parsing
- **Permission prompts:** Some active tool calls may still prompt for per-call approval even with Mode 2 — this is expected harness behavior

## 🤝 Contributing

This is an opinionated skill — contributions are welcome but please respect the design constraints:

1. **No new test levels without ownership-mode mapping** — every test category must specify Mode 1 or Mode 2
2. **Every new check must include a False Positive Guard entry** — when is this finding not actually a finding?
3. **Evidence-driven only** — no speculation in playbooks; every claim needs an observable signal
4. **No automation of destructive tests** — DoS, brute-force, mass scanning stay out of scope
5. **Turkish reports** — the report template is locked in Turkish; technical terms in English

To add a new test level:
1. Create `references/level-X-<name>.md` with the playbook
2. Update `SKILL.md` level table
3. Specify Mode requirement
4. Add scripts to `scripts/` if needed
5. Add a test case to `evals/evals.json` and run the eval cycle

## 📜 License

**[MIT](LICENSE)** — full open source. You can use, modify, distribute, sublicense, and sell. The only requirement is to preserve the copyright notice.

## ⚖️ Ethics & Authorized Use

The MIT license does not restrict how you use the software, but the skill is **designed for authorized security testing only**. See [ETHICS.md](ETHICS.md) for the intended-use statement, built-in safeguards (two-mode ownership gate), relevant legal frameworks (CFAA / TCK 243-245 / EU Directive 2013/40 / etc.), and responsible-disclosure guidance.

The skill itself rejects requests to test domains the user has not proven to own — not as a legal restriction, but as defensive design.

## 🗺️ Roadmap

Possible enhancements (not committed):

- [ ] CT log subdomain lookup script (`scripts/ct_subdomains.sh`)
- [ ] Caddyfile validator script that checks a candidate config against the skill's recommended headers
- [ ] Cloudflare/WAF detection module (so the skill warns when ownership-proof file might be cached)
- [ ] Multi-domain batch mode (run L1 across a domain list with single ownership proof)
- [ ] JSON findings export (in addition to Markdown report) for CI/CD ingestion

## 🙋 FAQ

**Q: Does it work for non-Turkish projects?**
A: The skill triggers in English too, and the test playbooks are language-neutral. But the report output is Turkish (technical terms in English). To produce English reports, fork and translate `assets/report-template.md` and `references/report-template.md`.

**Q: Why two ownership modes instead of just Mode 2?**
A: Mode 1 lets users get a quick passive-recon report without server access (e.g., reviewing a SaaS site you administer but can't upload files to). Mode 2 is required only when active testing is needed.

**Q: Can it run authenticated DAST automatically?**
A: No — Level 3 requires explicit user approval **and** the user manually provides test credentials in-session. The skill never persists credentials.

**Q: What about cloud-managed hosts (Vercel, Netlify)?**
A: The skill notes provider ToS requirements (AWS Penetration Testing rules, Vercel acceptable-use, etc.) and reminds the user to check before active testing. Passive recon (L1) is generally fine on managed hosts.

**Q: Does it handle CDN/WAF?**
A: Mode 2 token files are normally not CDN-cached (Cloudflare excludes `/.well-known/`). For active testing, the skill suggests temporarily allowlisting the test IP or disabling WAF challenges — but this is a user decision.
