#!/usr/bin/env bash
#
# mayhem/build.sh — build canvas's libFuzzer targets (go-118-fuzz-build + clang/ASan link) and the
# KAT probe used by mayhem/test.sh. Re-runnable and air-gapped on re-run: modules resolve from the
# in-image cache first (file proxy), the network only fills cache misses on the first build.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${SANITIZER_FLAGS=-fsanitize=address}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${STANDALONE_FUZZ_MAIN:=/opt/mayhem/StandaloneFuzzTargetMain.c}"
export CC CXX LIB_FUZZING_ENGINE SANITIZER_FLAGS MAYHEM_JOBS
: "${GO_DEBUG_FLAGS:=-g -gdwarf-3}"
# Go emits DWARF 4; the clang-compiled shims (first CUs) carry DWARF 3.
export CGO_CFLAGS="${CGO_CFLAGS:-} $GO_DEBUG_FLAGS" CGO_CXXFLAGS="${CGO_CXXFLAGS:-} $GO_DEBUG_FLAGS"

export GOFLAGS="${GOFLAGS:--mod=mod}"
export GOPROXY="${GOPROXY:-file://$(go env GOMODCACHE)/cache/download,https://proxy.golang.org,direct}"

cd "$SRC"
go version

# The module's go.mod/go.sum get the go-118-fuzz-build testing shim; put them back on exit so the
# tree (and the mayhem branch) stays pristine.
BK="$(mktemp -d)"
cp go.mod "$BK/go.mod"; cp go.sum "$BK/go.sum"
restore() { cp "$BK/go.mod" "$SRC/go.mod"; cp "$BK/go.sum" "$SRC/go.sum"; rm -rf "$BK"; }
trap restore EXIT

go get github.com/AdamKorcz/go-118-fuzz-build/testing

mkdir -p "$SRC/mayhem/_build" "$SRC/mayhem/_stage"
SHIM_O="$SRC/mayhem/_build/go_runtime_ready.o"
LSAN_O="$SRC/mayhem/_build/lsan_off.o"
MAIN_O="$SRC/mayhem/_build/standalone_main.o"
$CC $GO_DEBUG_FLAGS -c "$SRC/mayhem/go_runtime_ready.c" -o "$SHIM_O"
$CXX $SANITIZER_FLAGS $GO_DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$LSAN_O"
$CC -x c $GO_DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$MAIN_O"

# <target>:<Fuzz func>:<harness dir>
TARGETS="fuzz_svg:FuzzSVG:svg fuzz_svgpath:FuzzSVGPath:svgpath fuzz_font:FuzzFont:font
fuzz_latex:FuzzLaTeX:latex fuzz_dvi:FuzzDVI:dvi fuzz_pathops:FuzzPathOps:pathops"

for spec in $TARGETS; do
  IFS=: read -r T FN DIR <<<"$spec"
  echo "=== building $T ($FN) ==="
  rm -rf "$SRC/mayhem/_stage/$DIR"; mkdir -p "$SRC/mayhem/_stage/$DIR"
  cp "$SRC/mayhem/$DIR/harness.go.src" "$SRC/mayhem/_stage/$DIR/fuzz_test.go"
  go-118-fuzz-build -func "$FN" -o "$SRC/mayhem/_build/$T.a" "github.com/tdewolff/canvas/mayhem/_stage/$DIR" \
    || go-118-fuzz-build -func "$FN" -o "$SRC/mayhem/_build/$T.a" "$SRC/mayhem/_stage/$DIR"
  $CXX $SANITIZER_FLAGS $LIB_FUZZING_ENGINE $GO_DEBUG_FLAGS "$SHIM_O" "$LSAN_O" \
      "$SRC/mayhem/_build/$T.a" -o "/mayhem/$T"
  $CXX $SANITIZER_FLAGS $GO_DEBUG_FLAGS "$SHIM_O" "$LSAN_O" "$MAIN_O" \
      "$SRC/mayhem/_build/$T.a" -o "/mayhem/$T-standalone"
  nm "/mayhem/$T" | grep ' T LLVMFuzzerInitialize$' >/dev/null \
    || { echo "build.sh: init shim missing from $T" >&2; exit 1; }
done

# KAT probe for test.sh: NORMAL flags (no sanitizer), cgo => dynamically linked.
echo "=== building kat probe ==="
(cd "$SRC" && CGO_ENABLED=1 go build -o "$SRC/mayhem/_build/kat" ./mayhem/kat)
file "$SRC/mayhem/_build/kat" | grep 'dynamically linked' >/dev/null \
  || { echo "build.sh: kat probe is not dynamically linked" >&2; exit 1; }
echo "build.sh complete"
