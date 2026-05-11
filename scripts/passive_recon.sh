#!/usr/bin/env bash
# Passive reconnaissance batch — Level 1 checks.
# Non-intrusive: only HEAD/GET to public URLs.
#
# Usage: passive_recon.sh <domain>
# Output: JSON to stdout, summary to stderr.

set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <domain>" >&2
    exit 1
fi

DOMAIN="$1"
BASE="https://${DOMAIN}"
TIMEOUT=10

echo "{"
echo "  \"domain\": \"$DOMAIN\","
echo "  \"timestamp\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\","

# --- Main page headers ---
echo "  \"main_headers\": {"
HEADERS=$(curl -sI -L --max-time $TIMEOUT "$BASE/" 2>/dev/null || true)
for h in Strict-Transport-Security Content-Security-Policy X-Frame-Options X-Content-Type-Options Referrer-Policy Permissions-Policy Cross-Origin-Opener-Policy Cross-Origin-Resource-Policy X-Powered-By Server; do
    val=$(echo "$HEADERS" | grep -i "^${h}:" | head -1 | sed -E "s/^${h}:[[:space:]]*//I; s/\r$//" || true)
    if [ -z "$val" ]; then
        echo "    \"$h\": null,"
    else
        # escape quotes
        esc=$(echo "$val" | sed 's/"/\\"/g')
        echo "    \"$h\": \"$esc\","
    fi
done | sed '$ s/,$//'
echo "  },"

# --- HTTP method matrix on / ---
echo "  \"http_methods\": {"
for m in GET HEAD OPTIONS POST PUT DELETE PATCH TRACE CONNECT; do
    code=$(curl -s -o /dev/null -w "%{http_code}" -X "$m" --max-time $TIMEOUT "$BASE/" || echo "000")
    echo "    \"$m\": $code,"
done | sed '$ s/,$//'
echo "  },"

# --- HTTP plain port 80 ---
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT "http://${DOMAIN}/" || echo "000")
echo "  \"http_plain_status\": \"$HTTP_CODE\","

# --- Sensitive paths ---
echo "  \"sensitive_paths\": {"
SENSITIVE=(
    "robots.txt" "sitemap.xml" ".well-known/security.txt"
    ".env" ".env.local" ".env.production"
    ".git/config" ".git/HEAD" ".DS_Store"
    "package.json" "package-lock.json"
    "next.config.js" "config.json" "config.yml"
    "swagger" "swagger.json" "openapi.json" "graphql"
    "admin" "phpmyadmin" "wp-admin" "wp-login.php"
    "server-status" "backup.zip" "backup.sql" "dump.sql"
)
for p in "${SENSITIVE[@]}"; do
    code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 8 "$BASE/$p" || echo "000")
    echo "    \"/$p\": $code,"
done | sed '$ s/,$//'
echo "  },"

# --- Common app routes ---
echo "  \"app_routes\": {"
ROUTES=(
    "" "login" "signup" "register" "forgot-password" "reset-password"
    "dashboard" "profile" "settings" "account" "users" "admin" "me"
    "api" "api/health" "api/v1" "api/auth" "api/users"
    "api/auth/login" "api/auth/session" "api/auth/me"
    "hooks" "webhooks" "webhook"
)
for r in "${ROUTES[@]}"; do
    code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 8 "$BASE/$r" || echo "000")
    echo "    \"/$r\": $code,"
done | sed '$ s/,$//'
echo "  },"

# --- CORS preflight test ---
ACAO=$(curl -sI -X OPTIONS \
    -H "Origin: https://evil.example" \
    -H "Access-Control-Request-Method: POST" \
    --max-time $TIMEOUT "$BASE/api/auth/login" 2>/dev/null \
    | grep -i "^access-control-allow-origin:" | head -1 \
    | sed -E 's/^[Aa]ccess-[Cc]ontrol-[Aa]llow-[Oo]rigin:[[:space:]]*//; s/\r$//' || true)
if [ -z "$ACAO" ]; then
    echo "  \"cors_evil_origin_reflected\": null,"
else
    esc=$(echo "$ACAO" | sed 's/"/\\"/g')
    echo "  \"cors_evil_origin_reflected\": \"$esc\","
fi

# --- TLS certificate ---
CERT=$(echo | timeout 10 openssl s_client -connect "${DOMAIN}:443" -servername "$DOMAIN" 2>/dev/null \
    | openssl x509 -noout -issuer -subject -dates 2>/dev/null || true)
if [ -z "$CERT" ]; then
    echo "  \"tls\": null"
else
    issuer=$(echo "$CERT" | grep "^issuer=" | sed 's/issuer=//' | head -c 200)
    notAfter=$(echo "$CERT" | grep "^notAfter=" | sed 's/notAfter=//')
    echo "  \"tls\": {"
    echo "    \"issuer\": \"$(echo "$issuer" | sed 's/"/\\"/g')\","
    echo "    \"not_after\": \"$(echo "$notAfter" | sed 's/"/\\"/g')\""
    echo "  }"
fi

echo "}"
