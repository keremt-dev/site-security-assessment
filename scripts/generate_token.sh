#!/usr/bin/env bash
# Generate a tamper-resistant ownership token for site-security-assessment.
# Format: <uuid>-<unix-timestamp>
# UUID portion is random 32 hex chars in 8-4-4-4-12 form.

set -euo pipefail

# Prefer openssl (portable, no Python launcher quirks on Windows).
# Fall back to python uuid.
if command -v openssl >/dev/null 2>&1; then
    HEX=$(openssl rand -hex 16)
    UUID="${HEX:0:8}-${HEX:8:4}-${HEX:12:4}-${HEX:16:4}-${HEX:20:12}"
elif python3 -c 'import uuid; print(uuid.uuid4())' >/tmp/_token 2>/dev/null && [ -s /tmp/_token ]; then
    UUID=$(cat /tmp/_token); rm -f /tmp/_token
elif python -c 'import uuid; print(uuid.uuid4())' >/tmp/_token 2>/dev/null && [ -s /tmp/_token ]; then
    UUID=$(cat /tmp/_token); rm -f /tmp/_token
else
    echo "ERROR: need openssl or python in PATH" >&2
    exit 1
fi

TS=$(date +%s)
echo "${UUID}-${TS}"
