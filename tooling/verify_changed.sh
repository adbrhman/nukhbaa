#!/usr/bin/env bash
# Checks what changed since a git ref (default HEAD, untracked files included):
# format, analyze, import lint and the affected tests. Test selection is a
# heuristic; Build Verification runs the full suites. Generated files never
# select tests; a changed ARB key selects through the code that reads it.
#
# usage: bash tooling/verify_changed.sh [base-ref]
set -Eeuo pipefail

base="${1:-HEAD}"
cd "$(git rev-parse --show-toplevel)"
git rev-parse --verify -q "$base^{commit}" >/dev/null || {
  echo "unknown ref: $base" >&2
  exit 2
}

mapfile -t changed < <(
  {
    git -c core.quotepath=off diff --name-only --no-renames "$base" --
    git -c core.quotepath=off ls-files --others --exclude-standard
  } | sort -u
)

dart_files=()   # existing changed Dart files, to format
dart_touched=0  # any Dart change, deletions included
arb_files=()
sql_changed=0
for f in "${changed[@]}"; do
  case "$f" in
    *.dart)
      dart_touched=1
      if [ -f "$f" ]; then dart_files+=("$f"); fi
      ;;
    *.arb) arb_files+=("$f") ;;
    *pubspec.yaml) dart_touched=1 ;;
    supabase/*) sql_changed=1 ;;
  esac
done

if [ "$sql_changed" = 1 ]; then
  echo "note: SQL changed; database tests run only in CI (db-tests.yml)."
fi
if [ "$dart_touched" = 0 ] && [ "${#arb_files[@]}" = 0 ]; then
  echo "OK: no Dart or ARB changes since $base."
  exit 0
fi

step() { printf '\n== [%s]\n' "$1"; }

step deps
flutter pub get

if [ -d apps/mobile ]; then
  if [ "${#arb_files[@]}" -gt 0 ]; then
    step gen-l10n
    (cd apps/mobile && flutter gen-l10n)
  fi
  needs_codegen=0
  if [ -z "$(find apps/mobile/lib -name '*.g.dart' -print -quit)" ]; then
    needs_codegen=1
  fi
  for f in "${dart_files[@]}"; do
    if grep -qE '^@(riverpod|Riverpod)' "$f"; then needs_codegen=1; fi
  done
  if [ "$needs_codegen" = 1 ]; then
    step codegen
    (cd apps/mobile && dart run build_runner build --delete-conflicting-outputs)
  fi
fi

if [ "${#dart_files[@]}" -gt 0 ]; then
  step format
  dart format --output=none --set-exit-if-changed "${dart_files[@]}"
fi

step analyze
dart analyze --fatal-warnings .

step import-lint
dart run tooling/import_lint/bin/import_lint.dart

# ---- affected tests ----
test_dirs=()
for d in packages/*/test apps/*/test tooling/*/test; do
  if [ -d "$d" ]; then test_dirs+=("$d"); fi
done

declare -A selected=()
matched=0 # set by add() for the changed file being mapped
add() {
  if [[ "$1" == *_test.dart && -f "$1" ]]; then
    selected["$1"]=1
    matched=1
  fi
}
add_matching() { # grep options and pattern
  local hit
  while IFS= read -r hit; do add "$hit"; done < <(
    grep -rl --include='*_test.dart' "$@" "${test_dirs[@]}" 2>/dev/null || true
  )
}

# Written by a tool: importing it says nothing about what changed.
generated() {
  [[ "$1" == */lib/l10n/app_localizations*.dart || "$1" == *.g.dart ||
    "$1" == *.freezed.dart ]]
}

# The keys whose message differs from the base ref, added and removed included.
changed_arb_keys() {
  python3 -c '
import json, pathlib, subprocess, sys

base, path = sys.argv[1], sys.argv[2]
old = subprocess.run(
    ["git", "show", base + ":" + path], capture_output=True, encoding="utf-8"
)
before = json.loads(old.stdout) if old.returncode == 0 else {}
file = pathlib.Path(path)
after = json.loads(file.read_text(encoding="utf-8")) if file.exists() else {}
for key in sorted(set(before) | set(after)):
    if not key.startswith("@") and before.get(key) != after.get(key):
        print(key)
' "$base" "$1"
}

# Code and tests that read a changed key are affected like changed files.
arb_users=()
if [ "${#arb_files[@]}" -gt 0 ]; then
  keys=""
  for f in "${arb_files[@]}"; do
    found="$(changed_arb_keys "$f")"
    keys+="$found"$'\n'
  done
  alternatives="$(printf '%s' "$keys" | sed '/^$/d' | sort -u | paste -sd'|' -)"
  if [ -n "$alternatives" ]; then
    # l10n.key, ar.key, AppLocalizations.of(context).key, or a wrapped ".key".
    pattern="((l10n|_?ar|en|\))\.|^[[:space:]]*\.)($alternatives)\b"
    mapfile -t arb_users < <(
      grep -rlE --include='*.dart' -e "$pattern" \
        packages/*/lib apps/*/lib packages/*/test apps/*/test 2>/dev/null || true
    )
  fi
fi

uncovered=()
if [ "${#test_dirs[@]}" -gt 0 ]; then
  if [ "${#arb_files[@]}" -gt 0 ]; then
    for dir in "${test_dirs[@]}"; do # the tests that guard the texts themselves
      for t in "$dir"/l10n/*_test.dart; do add "$t"; done
    done
  fi
  for f in "${changed[@]}" "${arb_users[@]}"; do
    [[ "$f" == *.dart ]] || continue
    if generated "$f"; then continue; fi
    stem="$(basename "$f" .dart)"
    matched=0
    case "$f" in
      */test/*_test.dart) add "$f" ;;
      */test/*) add_matching -F -e "$stem.dart'" ;;
      */lib/*)
        while IFS= read -r hit; do add "$hit"; done < <(
          find "${test_dirs[@]}" -name "${stem}_test.dart"
        )
        add_matching -F -e "/${f#*/lib/}'"
        # Barrel exports hide file paths, so match the declared type names too.
        if [ -f "$f" ]; then
          while IFS= read -r name; do add_matching -w -F -e "$name"; done < <(
            sed -nE 's/^((abstract|final|sealed|base|interface|mixin) +)*(class|enum|mixin|extension type) +([A-Z][A-Za-z0-9_]*).*/\4/p' "$f"
          )
        fi
        if [ "$matched" = 0 ]; then uncovered+=("$f"); fi
        ;;
    esac
  done
fi

if [ "${#selected[@]}" -gt 0 ]; then
  mapfile -t tests < <(printf '%s\n' "${!selected[@]}" | sort)
  for dir in "${test_dirs[@]}"; do
    pkg="${dir%/test}"
    in_pkg=()
    for t in "${tests[@]}"; do
      if [[ "$t" == "$pkg/"* ]]; then in_pkg+=("${t#"$pkg/"}"); fi
    done
    [ "${#in_pkg[@]}" -gt 0 ] || continue
    step "test $pkg (${#in_pkg[@]} files)"
    (cd "$pkg" && flutter test --no-pub --reporter=failures-only "${in_pkg[@]}")
  done
else
  echo "note: no affected test files found."
fi

# A changed source file with no matching test is reported, not hidden.
for f in "${uncovered[@]}"; do
  echo "note: no test matched $f."
done
printf '\nOK: %d changed file(s), %d test file(s) run.\n' "${#changed[@]}" "${#selected[@]}"
