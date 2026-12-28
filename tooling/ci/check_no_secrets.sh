#!/usr/bin/env bash
# Fails when a tracked file is a key file or holds a private secret. The
# repository is public. Prints file names only, never the matched text.
# Not covered: git history, and secrets with no recognisable shape
# (passwords, provider API keys).
set -Eeuo pipefail
cd "$(git rev-parse --show-toplevel)"
bad=0

names='\.(jks|keystore|p12|pfx|p8|pem|key)$|(^|/)(key\.properties|keystore_b64\.txt|google-services\.json|GoogleService-Info\.plist)$|(^|/)[^/]*service[-_]?account[^/]*\.json$|(^|/)\.env(\.[^/]+)?$'
found="$(git ls-files | grep -E "$names" | grep -vE '(^|/)\.env\.example$' || true)"
if [ -n "$found" ]; then
  echo "tracked key or secret file:"; echo "$found"; bad=1
fi

# The last three are base64 of "role":"service_role" at its three offsets.
# The one excluded test holds a throwaway RSA key made for that test.
found="$(git grep -I -l -E \
  -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' \
  -e 'sb_secret_[A-Za-z0-9_-]{16,}' \
  -e 'gh[pousr]_[A-Za-z0-9]{36}' \
  -e 'github_pat_[A-Za-z0-9_]{50,}' \
  -e 'InJvbGUiOiJz''ZXJ2aWNlX3JvbGUi' \
  -e 'Jyb2xlIjoi''c2VydmljZV9yb2xlI' \
  -e 'icm9sZSI6In''NlcnZpY2Vfcm9sZS' \
  -- . ':(exclude)packages/infrastructure/test/notification/fcm_push_sender_test.dart' || true)"
if [ -n "$found" ]; then
  echo "secret pattern in:"; echo "$found"; bad=1
fi

[ "$bad" = 0 ] || exit 1
echo "no key files or secret patterns in tracked files"
