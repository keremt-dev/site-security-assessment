#!/usr/bin/env python3
"""
Analyze HTTP response headers for a target domain.
Reports missing security headers and information-disclosure headers,
and generates a copy-paste Caddyfile + nginx snippet.

Usage:
    python header_analyzer.py <domain>
    python header_analyzer.py https://example.com/login
"""

import sys
import urllib.request
import urllib.error
import ssl

REQUIRED_SECURITY = {
    "Strict-Transport-Security": (
        "MITM downgrade / SSL stripping korumasi",
        'max-age=31536000; includeSubDomains',
    ),
    "Content-Security-Policy": (
        "XSS sonrasi etki azaltma",
        "default-src 'self'; frame-ancestors 'none'; base-uri 'self'",
    ),
    "X-Frame-Options": (
        "Clickjacking korumasi (CSP frame-ancestors yoksa)",
        "DENY",
    ),
    "X-Content-Type-Options": (
        "MIME sniffing korumasi",
        "nosniff",
    ),
    "Referrer-Policy": (
        "Cross-origin URL leak azaltma",
        "strict-origin-when-cross-origin",
    ),
    "Permissions-Policy": (
        "Tarayici feature izinleri kisitlamasi",
        "camera=(), microphone=(), geolocation=()",
    ),
    "Cross-Origin-Opener-Policy": (
        "Process isolation (Spectre)",
        "same-origin",
    ),
    "Cross-Origin-Resource-Policy": (
        "Cross-origin asset fetch kisitlamasi",
        "same-origin",
    ),
}

DISCLOSURE = [
    "X-Powered-By",
    "Server",
    "X-AspNet-Version",
    "X-AspNetMvc-Version",
    "X-Runtime",
    "X-Generator",
    "X-Drupal-Cache",
    "X-Nextjs-Cache",
    "X-Nextjs-Prerender",
    "X-Nextjs-Stale-Time",
]


def fetch_headers(url: str) -> dict:
    ctx = ssl.create_default_context()
    req = urllib.request.Request(url, method="HEAD")
    try:
        with urllib.request.urlopen(req, timeout=15, context=ctx) as r:
            return {k: v for k, v in r.headers.items()}
    except urllib.error.HTTPError as e:
        return {k: v for k, v in e.headers.items()}


def normalize(url: str) -> str:
    if not url.startswith(("http://", "https://")):
        return f"https://{url}/"
    return url


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2

    url = normalize(sys.argv[1])
    print(f"Analyzing: {url}\n")

    try:
        headers = fetch_headers(url)
    except Exception as e:
        print(f"ERROR fetching {url}: {e}", file=sys.stderr)
        return 1

    lower_headers = {k.lower(): v for k, v in headers.items()}

    # --- Missing security headers ---
    print("=" * 60)
    print("EKSIK GUVENLIK HEADER'LARI")
    print("=" * 60)
    missing = []
    for h, (rationale, suggested) in REQUIRED_SECURITY.items():
        if h.lower() not in lower_headers:
            missing.append(h)
            print(f"  [MISSING] {h}")
            print(f"            -> {rationale}")
            print(f"            -> Onerilen: {suggested}")
    if not missing:
        print("  (hicbir kritik header eksik degil)")

    # --- Disclosure headers present ---
    print()
    print("=" * 60)
    print("KALDIRILMASI ONERILEN INFO-DISCLOSURE HEADER'LARI")
    print("=" * 60)
    found_disclosure = []
    for h in DISCLOSURE:
        if h.lower() in lower_headers:
            val = lower_headers[h.lower()]
            found_disclosure.append(h)
            print(f"  [DISCLOSED] {h}: {val}")
    if not found_disclosure:
        print("  (info-disclosure header gorulmedi)")

    # --- Caddyfile snippet ---
    if missing or found_disclosure:
        print()
        print("=" * 60)
        print("ONERILEN CADDYFILE BLOGU")
        print("=" * 60)
        print(generate_caddyfile(url, missing, found_disclosure))
        print()
        print("=" * 60)
        print("ONERILEN NGINX BLOGU")
        print("=" * 60)
        print(generate_nginx(missing, found_disclosure))

    return 0 if not missing else 1


def generate_caddyfile(url: str, missing: list, disclosed: list) -> str:
    host = url.split("://", 1)[1].split("/", 1)[0]
    lines = [f"{host} {{", "    header {"]
    for h in missing:
        _, suggested = REQUIRED_SECURITY[h]
        if h == "Content-Security-Policy":
            # Use Report-Only initially to avoid breakage
            lines.append(
                f'        Content-Security-Policy-Report-Only "{suggested}; '
                "script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; "
                "img-src 'self' data: https:; font-src 'self' data:; connect-src 'self'; "
                'form-action \'self\'"'
            )
        else:
            lines.append(f'        {h} "{suggested}"')
    for h in disclosed:
        lines.append(f"        -{h}")
    lines.append("    }")
    lines.append("    reverse_proxy localhost:3000")
    lines.append("}")
    return "\n".join(lines)


def generate_nginx(missing: list, disclosed: list) -> str:
    lines = ["server {", "    listen 443 ssl http2;", "    server_name <your-domain>;", ""]
    for h in missing:
        _, suggested = REQUIRED_SECURITY[h]
        if h == "Content-Security-Policy":
            lines.append(
                f'    add_header Content-Security-Policy-Report-Only "{suggested}" always;'
            )
        else:
            lines.append(f'    add_header {h} "{suggested}" always;')
    for h in disclosed:
        lines.append(f"    proxy_hide_header {h};")
    lines.append("    # ... your existing config ...")
    lines.append("}")
    return "\n".join(lines)


if __name__ == "__main__":
    sys.exit(main())
