#!/usr/bin/env bash
#
# mayhem/test.sh — known-answer checks of canvas's parsers/path algebra/layout through a
# dynamically linked probe (mayhem/kat, built by build.sh). Each line of its output is compared to
# an expected value; a neutered or wrong program fails.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SRC:=/mayhem}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

KAT="$SRC/mayhem/_build/kat"
[ -x "$KAT" ] || { echo "test.sh: $KAT missing (build.sh bug)" >&2; emit_ctrf kat 0 1; exit 1; }
OUT="$("$KAT" 2>&1)"
echo "$OUT"

passed=0; failed=0
check() { # <unused> <expected full line>
  if grep -qxF -- "$2" <<<"$OUT"; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL: expected '$2'" >&2; fi
}
check x 'path.string: M10 10L20 10L20 20z <nil>'
check x 'path.bounds: 0 0 10 5'
check x 'path.and: M5 5L10 5L10 10L5 10z'
check x 'path.or: M0 0L10 0L10 5L15 5L15 15L5 15L5 10L0 10z'
check x 'path.not: M0 0L10 0L10 5L5 5L5 10L0 10z'
check x 'svg.size: 113.38582677165356 75.59055118110237'
check x 'latex.empty: false'
check x 'font.name: DejaVuSerif'
check x 'font.width: 9.54'
emit_ctrf go-kat "$passed" "$failed"
