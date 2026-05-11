# Ethics & Authorized Use

This document is **not a license restriction** — the project is MIT-licensed
and the MIT permissions remain unmodified. This is a non-binding statement
of intended use.

## Designed For

- **Defensive security research** on your own systems
- **Authorized penetration testing** with written permission from the asset owner
- **CTF challenges, lab environments, and educational contexts**
- **Bug bounty programs** within their published scope
- **Red team / blue team exercises** with explicit organizational authorization

## NOT Designed For

- Testing systems you do not own or have not been explicitly authorized to test
- Mass scanning of internet-facing targets
- Bypassing access controls or evading detection on production systems you do not own
- Facilitating unauthorized data access, privilege escalation, or service disruption
- Aggregating findings from third-party sites without coordinated disclosure

## Built-In Safeguards

The skill includes a **two-mode ownership gate** specifically because the
authors believe security tooling should make unauthorized use harder, not
easier:

- **Mode 1 (email-match):** Only unlocks passive reconnaissance, requiring the
  user's session email-domain to match the target
- **Mode 2 (token-file):** Requires server-side write access to the target
  via `/.well-known/owner-<token>.txt`, which provides objective ownership
  proof before active testing is permitted

These gates are not legal protection — they are defensive design. The user
is responsible for verifying that their use is authorized.

## Legal Frameworks to Consider

Unauthorized security testing may violate:

- **USA:** Computer Fraud and Abuse Act (18 U.S.C. § 1030)
- **Türkiye:** Türk Ceza Kanunu Madde 243-245 (bilişim sistemlerine müdahale)
- **EU:** Directive 2013/40/EU (Attacks against information systems)
- **UK:** Computer Misuse Act 1990
- **Provider-specific:** AWS Penetration Testing rules of engagement, Vercel
  acceptable-use policy, Cloudflare ToS, GitHub Bug Bounty Program rules, etc.

This list is illustrative, not exhaustive. Consult qualified legal counsel
for your jurisdiction and engagement.

## Responsible Disclosure

If you find a vulnerability in someone else's system (intentionally or
accidentally) using this skill or any other tool:

1. **Do not exploit it.**
2. Check whether the organization has a published security contact
   (`.well-known/security.txt` per [RFC 9116](https://www.rfc-editor.org/rfc/rfc9116)
   or a [HackerOne](https://hackerone.com/) / [Bugcrowd](https://www.bugcrowd.com/)
   program).
3. Report privately, give reasonable time to remediate, and follow the
   organization's coordinated-disclosure timeline.
4. Do not publish details until remediation is confirmed or the disclosure
   window has elapsed.

## Disclaimer

The MIT license expressly disclaims warranty and liability. This ETHICS
document is a non-binding guide to intended use; it does not create
additional legal obligations beyond what applicable law already imposes.

The authors do not endorse, encourage, or accept responsibility for misuse
of this software.
