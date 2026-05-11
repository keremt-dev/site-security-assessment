#!/usr/bin/env bash
# Verify ownership proof file at https://<domain>/.well-known/owner-<token>.txt
#
# Usage: verify_ownership.sh <domain> <token> <email>
# Exit codes:
#   0  ok, ownership verified
#   1  fetch failed (network or HTTP non-200)
#   2  content mismatch
#   3  invalid argument
#   4  timestamp too old (>24h)

set -euo pipefail

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <domain> <token> <email>" >&2
    exit 3
fi

DOMAIN="$1"
TOKEN="$2"
EMAIL="$3"
URL="https://${DOMAIN}/.well-known/owner-${TOKEN}.txt"

# Fetch
HTTP_CODE=$(curl -s -o /tmp/owner-proof.txt -w "%{http_code}" --max-time 15 "$URL" || echo "000")

if [ "$HTTP_CODE" != "200" ]; then
    echo "FAIL: HTTP $HTTP_CODE from $URL" >&2
    exit 1
fi

BODY=$(cat /tmp/owner-proof.txt)

# 1) literal header
if ! grep -qF "site-security-assessment-ownership-proof" <<< "$BODY"; then
    echo "FAIL: missing literal header 'site-security-assessment-ownership-proof'" >&2
    exit 2
fi

# 2) token line (case-insensitive)
if ! grep -qiE "^token:[[:space:]]*${TOKEN}[[:space:]]*$" <<< "$BODY"; then
    echo "FAIL: token mismatch" >&2
    exit 2
fi

# 3) issued-to (case-insensitive email match)
EMAIL_LOWER=$(echo "$EMAIL" | tr '[:upper:]' '[:lower:]')
if ! grep -qiE "^issued-to:[[:space:]]*${EMAIL_LOWER}[[:space:]]*$" <<< "$BODY"; then
    echo "FAIL: issued-to mismatch (expected $EMAIL_LOWER)" >&2
    exit 2
fi

# 4) target (case-insensitive domain match)
DOMAIN_LOWER=$(echo "$DOMAIN" | tr '[:upper:]' '[:lower:]')
if ! grep -qiE "^target:[[:space:]]*${DOMAIN_LOWER}[[:space:]]*$" <<< "$BODY"; then
    echo "FAIL: target mismatch (expected $DOMAIN_LOWER)" >&2
    exit 2
fi

# 5) issued-at (within last 24h)
ISSUED_AT=$(grep -iE "^issued-at:" <<< "$BODY" | head -1 | sed -E 's/^[Ii]ssued-at:[[:space:]]*//; s/[[:space:]]*$//')
if [ -z "$ISSUED_AT" ]; then
    echo "FAIL: missing issued-at" >&2
    exit 2
fi

# Parse ISO-8601 and compare to now
NOW=$(date +%s)
ISSUED_EPOCH=$(python3 -c "
import sys
from datetime import datetime, timezone
s = '$ISSUED_AT'.replace('Z', '+00:00')
try:
    dt = datetime.fromisoformat(s)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    print(int(dt.timestamp()))
except Exception as e:
    print('ERR', file=sys.stderr); sys.exit(1)
" 2>/dev/null || echo "ERR")

if [ "$ISSUED_EPOCH" = "ERR" ]; then
    echo "FAIL: cannot parse issued-at '$ISSUED_AT'" >&2
    exit 2
fi

AGE=$((NOW - ISSUED_EPOCH))
if [ "$AGE" -lt -300 ]; then
    echo "FAIL: issued-at is in the future (skew $AGE s)" >&2
    exit 4
fi
if [ "$AGE" -gt 86400 ]; then
    echo "FAIL: issued-at older than 24h (age ${AGE}s)" >&2
    exit 4
fi

echo "OK: ownership verified for $DOMAIN (token age ${AGE}s)"
exit 0
