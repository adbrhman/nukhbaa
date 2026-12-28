#!/usr/bin/env bash
# Tests retry_due.sh and verify_changed.sh in a throwaway repository with stub
# dart/flutter binaries. Needs bash and git only.
set -Eeuo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1" >&2; exit 1; }

# retry_due: due, exactly today, future and malformed lines.
printf '%s\n' \
  '- RETRY-AFTER: 2027-01-01 | old | r' \
  '- RETRY-AFTER: 2027-02-01 | today | r' \
  '- RETRY-AFTER: 2027-03-01 | later | r' \
  '- RETRY-AFTER: soon | bad | r' >"$tmp/log.md"
due="$(bash "$root/tooling/ci/retry_due.sh" "$tmp/log.md" 2027-02-01)"
[ "$(printf '%s\n' "$due" | wc -l)" = 2 ] || fail "retry_due count: $due"
[[ "$due" != *later* ]] || fail "retry_due listed a future task"

# verify_changed
repo="$tmp/repo"
mkdir -p "$tmp/bin" "$repo/packages/domain/lib/src" "$repo/packages/domain/test"
for tool in dart flutter; do
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s/calls"\n' "$tool" "$tmp" >"$tmp/bin/$tool"
  chmod +x "$tmp/bin/$tool"
done
cd "$repo"
git init -q
echo 'final class Score {}' >packages/domain/lib/src/score.dart
echo 'void main() { Score(); }' >packages/domain/test/rules_test.dart
echo 'void main() {}' >packages/domain/test/other_test.dart
git add -A
git -c user.name=t -c user.email=t@t commit -qm base
run() { : >"$tmp/calls"; PATH="$tmp/bin:$PATH" bash "$root/tooling/verify_changed.sh" "$@" >"$tmp/out"; }

run || fail "clean tree"
[ ! -s "$tmp/calls" ] || fail "clean tree ran tools"

echo 'final class Score { int get value => 3; }' >packages/domain/lib/src/score.dart
run || fail "changed source"
grep -q 'dart analyze --fatal-warnings' "$tmp/calls" || fail "analyze not run"
grep -q 'flutter test .* test/rules_test.dart' "$tmp/calls" || fail "test by type name not selected"
grep -q 'other_test' "$tmp/calls" && fail "unrelated test selected"

printf '#!/usr/bin/env bash\n[ "$1" != analyze ]\n' >"$tmp/bin/dart"
if run 2>/dev/null; then fail "a failing analyze passed"; fi

echo "OK: agent checks"
