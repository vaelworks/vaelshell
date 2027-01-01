#!/usr/bin/env bash
# Unified, hardened Linux cross-compiler for Blood binaries (modeled on
# vaelway/eng/build-target.sh, extended with native C FFI cross-compilation).
#
# Supports all 8 release targets from a single Linux (x86_64) build host:
#   linux-amd64-gnu    -> x86_64-unknown-linux-gnu    (zig cc -target x86_64-linux-gnu.2.28 -pie -s)
#   linux-arm64-gnu    -> aarch64-unknown-linux-gnu   (zig cc -target aarch64-linux-gnu.2.28 -pie -s)
#   linux-amd64-musl   -> x86_64-unknown-linux-musl   (zig cc -target x86_64-linux-musl -static -s)
#   linux-arm64-musl   -> aarch64-unknown-linux-musl  (zig cc -target aarch64-linux-musl -static -s)
#   darwin-amd64       -> x86_64-apple-darwin         (llvm-link + zig cc -target x86_64-macos.14.0)
#   darwin-arm64       -> aarch64-apple-darwin        (llvm-link + zig cc -target aarch64-macos.14.0)
#   windows-amd64      -> x86_64-pc-windows-msvc      (lld-link + xwin)
#   windows-arm64      -> aarch64-pc-windows-msvc     (lld-link + xwin)
#
# The vaelway spellings linux-amd64, linux-arm64, macos-amd64, macos-arm64
# are accepted as aliases.
#
# Native C FFI wiring: `blood build --emit ir` writes MANIFEST.txt with
# (blood 0.0.29, verified against vaelshell.cli.main):
#   cflags: <flags for the .ll shards>
#   native-cflags: <flags for the next native-src>   (repeated per source)
#   native-src: native/pNNNN/c/<file>.c <size> <blake3>
# Sources live under <ir-dir>/native/pNNNN/c/ (headers beside them).
# This script compiles every native-src with the target toolchain
# (zig cc -target for Linux/macOS; clang --target + xwin include dirs for
# Windows, keeping each source's own native-cflags) and links the objects
# alongside the IR shard objects. `native-inc:` / `native-lib:` /
# `native-cflag:` lines are also honored if a future manifest emits them.
# AWS-LC archives (neotales.crypto.awslc/neotales.tls.awslc) are not
# listed in the 0.0.29 manifest; they are resolved from the Blood
# package cache (see ARCHIVE_LIBS below) and linked when present for
# the target.
#
# Usage:
#   ./eng/build-target.sh <slug> <entry> <output-path>
#
# Environment:
#   XWIN_DIR       Path to splatted xwin sysroot (required for windows-* targets)
#   GLIBC_FLOOR    Minimum glibc version for Linux GNU targets (default: 2.28)
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 <linux-amd64-gnu|linux-arm64-gnu|linux-amd64-musl|linux-arm64-musl|darwin-amd64|darwin-arm64|windows-amd64|windows-arm64> <entry> <output-path>" >&2
  exit 2
fi

SLUG="$1"
ENTRY="$2"
OUT="$3"
GLIBC_FLOOR="${GLIBC_FLOOR:-2.28}"
MACOS_MIN_VERSION="${MACOS_MIN_VERSION:-14.0}"

# Portable ISA baseline across all 8 targets (avoids host-specific AVX2 / v8.2a / apple-m1).
export BLOOD_CPU=generic

case "$SLUG" in
  linux-amd64|linux-amd64-gnu)
    TRIPLE="x86_64-unknown-linux-gnu"
    OS_KIND="linux"
    ZIG_TARGET="x86_64-linux-gnu.${GLIBC_FLOOR}"
    EXPECT_FILE="ELF 64-bit LSB pie executable, x86-64"
    ;;
  linux-arm64|linux-arm64-gnu)
    TRIPLE="aarch64-unknown-linux-gnu"
    OS_KIND="linux"
    ZIG_TARGET="aarch64-linux-gnu.${GLIBC_FLOOR}"
    EXPECT_FILE="ELF 64-bit LSB pie executable, ARM aarch64"
    ;;
  linux-amd64-musl)
    TRIPLE="x86_64-unknown-linux-musl"
    OS_KIND="linux-musl"
    ZIG_TARGET="x86_64-linux-musl"
    EXPECT_FILE="ELF 64-bit LSB executable, x86-64"
    ;;
  linux-arm64-musl)
    TRIPLE="aarch64-unknown-linux-musl"
    OS_KIND="linux-musl"
    ZIG_TARGET="aarch64-linux-musl"
    EXPECT_FILE="ELF 64-bit LSB executable, ARM aarch64"
    ;;
  darwin-amd64|macos-amd64)
    TRIPLE="x86_64-apple-darwin"
    OS_KIND="macos"
    CLANG_MACOS_TARGET="x86_64-apple-macosx${MACOS_MIN_VERSION}"
    ZIG_TARGET="x86_64-macos.${MACOS_MIN_VERSION}"
    EXPECT_FILE="Mach-O 64-bit x86_64 executable"
    ;;
  darwin-arm64|macos-arm64)
    TRIPLE="aarch64-apple-darwin"
    OS_KIND="macos"
    CLANG_MACOS_TARGET="arm64-apple-macosx${MACOS_MIN_VERSION}"
    ZIG_TARGET="aarch64-macos.${MACOS_MIN_VERSION}"
    EXPECT_FILE="Mach-O 64-bit arm64 executable"
    ;;
  windows-amd64)
    TRIPLE="x86_64-pc-windows-msvc"
    OS_KIND="windows"
    XWIN_ARCH="x86_64"
    EXPECT_MACHINE="0x8664"
    ;;
  windows-arm64)
    TRIPLE="aarch64-pc-windows-msvc"
    OS_KIND="windows"
    XWIN_ARCH="aarch64"
    EXPECT_MACHINE="0xAA64"
    ;;
  *)
    echo "ERROR: unsupported target slug '$SLUG'" >&2
    exit 2
    ;;
esac

# Crypto/TLS backend routing: `vaelshell.cli.main` provides AWS-LC
# (`neotales.crypto.awslc` + `neotales.tls.awslc`, pinned
# `neotales/awslc` v5.19.0-1 static archives) on all eight targets,
# including linux-amd64-musl, linux-arm64-musl and windows-arm64.
# `vaelshell.cli_unaudited.main` remains a clean optional pure-Blood
# unaudited entrypoint and is built only when explicitly requested.
case "$ENTRY" in
  vaelshell.cli.main)
    echo "==> [$SLUG] crypto/TLS backend: AWS-LC (neotales.crypto.awslc + neotales.tls.awslc) via $ENTRY"
    ;;
esac

if [ "$OS_KIND" = "windows" ]; then
  if [ -z "${XWIN_DIR:-}" ] || [ ! -d "$XWIN_DIR/crt/lib/$XWIN_ARCH" ]; then
    echo "ERROR: XWIN_DIR must point to a splatted xwin sysroot containing crt/lib/$XWIN_ARCH" >&2
    exit 1
  fi
fi

REPO_ROOT="$(cd -- "$(dirname -- "$0")/.." >/dev/null 2>&1 && pwd)"

# macOS cross-compile from Linux: zig ships no Security/CoreFoundation
# headers or stubs, so use eng/darwin-sdk unless a real SDK is provided.
DARWIN_INC_FLAGS=()
DARWIN_LINK_FLAGS=()
if [ "$OS_KIND" = "macos" ]; then
  if [ -n "${MACOS_SDK_DIR:-}" ]; then
    DARWIN_INC_FLAGS+=("-isystem" "$MACOS_SDK_DIR/usr/include")
    DARWIN_LINK_FLAGS+=("-F$MACOS_SDK_DIR/System/Library/Frameworks" -framework Security -framework CoreFoundation)
  else
    DARWIN_INC_FLAGS+=("-I$REPO_ROOT/eng/darwin-sdk/include")
    DARWIN_LINK_FLAGS+=("-L$REPO_ROOT/eng/darwin-sdk/lib" -lSecurity -lCoreFoundation)
  fi
fi

TMPDIR_WORK="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_WORK"' EXIT
mkdir -p "$(dirname "$OUT")" "$TMPDIR_WORK/obj"

echo "==> [$SLUG] emitting IR for $ENTRY ($TRIPLE, BLOOD_CPU=$BLOOD_CPU)"
blood build "$ENTRY" --emit ir --target "$TRIPLE" -o "$TMPDIR_WORK/ir"

MANIFEST="$TMPDIR_WORK/ir/MANIFEST.txt"
if [ ! -f "$MANIFEST" ]; then
  echo "ERROR: missing $MANIFEST after blood build --emit ir" >&2
  exit 1
fi

# Verify all non-empty target datalayout declarations across shards agree.
layouts="$(grep -h '^target datalayout = ' "$TMPDIR_WORK/ir"/*.ll | sort -u || true)"
layout_count="$(printf '%s\n' "$layouts" | sed '/^$/d' | wc -l)"
if [ "$layout_count" -ne 1 ]; then
  echo "ERROR: expected exactly 1 unique non-empty target datalayout across IR shards, found $layout_count:" >&2
  printf '%s\n' "$layouts" >&2
  exit 1
fi

# Extract Blood's exact MANIFEST.txt cflags (first `cflags:` line only;
# per-source lines are spelled `native-cflags:`).
CFLAGS_RAW="$(sed -n 's/^cflags: //p' "$MANIFEST" | head -n 1)"
read -r -a MANIFEST_CFLAGS <<< "$CFLAGS_RAW"

# Optional manifest-wide native include dirs / link inputs, if present.
NATIVE_INCS=()
while IFS= read -r inc_line; do
  [ -n "$inc_line" ] && NATIVE_INCS+=("$inc_line")
done <<< "$(sed -n 's/^native-inc: //p' "$MANIFEST" || true)"
NATIVE_LIBS=()
while IFS= read -r lib_line; do
  [ -n "$lib_line" ] && NATIVE_LIBS+=("$lib_line")
done <<< "$(sed -n 's/^native-lib: //p' "$MANIFEST" || true)"

INC_FLAGS=()
for inc in "${NATIVE_INCS[@]:-}"; do
  [ -n "$inc" ] && INC_FLAGS+=("-I$inc")
done

# AWS-LC static archives (`neotales.crypto.awslc` /
# `neotales.tls.awslc`, pinned `neotales/awslc` v5.19.0-1): Blood
# 0.0.29's emit-ir MANIFEST.txt does not list archive libs, but
# `blood build --emit ir` extracts them into the package cache
# ($BLOOD_PKG_CACHE/native/<archive-sha256>/lib/*.a|*.lib, keyed by the
# sha256 in each package's Ffi.archives). Resolve the archive for this
# target from the cached `neotales.crypto.awslc` package.blood
# (neotales.tls.awslc pins the same archive files) and link its libs;
# empty for non-AWS-LC entries. The v0.0.7 `Ffi.archives` target names
# mix spellings: GNU Linux uses `linux-x64`/`linux-arm64`, musl uses
# the full triples `x86_64-unknown-linux-musl` /
# `aarch64-unknown-linux-musl`, and Windows arm64 is `windows-arm64`.
ARCHIVE_LIBS=()
case "$TRIPLE" in
  x86_64-unknown-linux-musl) ARCHIVE_TARGET="x86_64-unknown-linux-musl" ;;
  aarch64-unknown-linux-musl) ARCHIVE_TARGET="aarch64-unknown-linux-musl" ;;
  x86_64-unknown-linux-gnu) ARCHIVE_TARGET="linux-x64" ;;
  aarch64-unknown-linux-gnu) ARCHIVE_TARGET="linux-arm64" ;;
  x86_64-apple-darwin) ARCHIVE_TARGET="macos-x64" ;;
  aarch64-apple-darwin) ARCHIVE_TARGET="macos-arm64" ;;
  x86_64-pc-windows-msvc) ARCHIVE_TARGET="windows-x64" ;;
  aarch64-pc-windows-msvc) ARCHIVE_TARGET="windows-arm64" ;;
  *) ARCHIVE_TARGET="" ;;
esac
if [ -n "$ARCHIVE_TARGET" ] && [ "$ENTRY" = "vaelshell.cli.main" ]; then
  BLOOD_PKG_CACHE_DIR="${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}"
  AW_SHIFT_BLOOD=""
  for cand in "$BLOOD_PKG_CACHE_DIR"/*/package.blood; do
    [ -f "$cand" ] || continue
    if grep -q 'name: "neotales.crypto.awslc"' "$cand" 2>/dev/null; then
      AW_SHIFT_BLOOD="$cand"
      break
    fi
  done
  if [ -n "$AW_SHIFT_BLOOD" ]; then
    ARCHIVE_SHA="$(awk -v t="\"$ARCHIVE_TARGET\"" '
      $0 ~ "target: " t { want=1 }
      want && /sha256:/ { gsub(/["]/, "", $2); print $2; exit }
    ' "$AW_SHIFT_BLOOD")"
    if [ -n "$ARCHIVE_SHA" ] && [ -d "$BLOOD_PKG_CACHE_DIR/native/$ARCHIVE_SHA/lib" ]; then
      for lib in "$BLOOD_PKG_CACHE_DIR/native/$ARCHIVE_SHA/lib"/*.a "$BLOOD_PKG_CACHE_DIR/native/$ARCHIVE_SHA/lib"/*.lib; do
        [ -f "$lib" ] && ARCHIVE_LIBS+=("$lib")
      done
      if [ "${#ARCHIVE_LIBS[@]}" -gt 0 ]; then
        echo "==> [$SLUG] AWS-LC archive libs (${ARCHIVE_TARGET}, sha256 ${ARCHIVE_SHA}): ${ARCHIVE_LIBS[*]}"
      fi
    fi
  fi
fi

# Compile every native-src C file for the target. A `native-cflags:` line
# applies to the group of `native-src:` lines that follow it (up to the next
# `native-cflags:` line) — e.g. the AWS-LC crypto/tls shims share one line
# carrying `-Inative/inc-0000` (relative to the IR dir).
NATIVE_OBJS=()
native_ext="o"
[ "$OS_KIND" = "windows" ] && native_ext="obj"
cur_native_flags=""
while IFS= read -r line; do
  case "$line" in
    "native-cflags: "*|"native-cflag: "*)
      cur_native_flags="${line#*: }"
      ;;
    "native-src: "*)
      rest="${line#native-src: }"
      src_rel="${rest%% *}"
      src_path="$TMPDIR_WORK/ir/$src_rel"
      if [ ! -f "$src_path" ]; then
        echo "ERROR: MANIFEST.txt lists native source '$src_rel' but $src_path does not exist" >&2
        exit 1
      fi
      pdir="$(basename "$(dirname "$(dirname "$src_rel")")")"
      tag="${pdir}_$(basename "$src_rel" .c)"
      obj="$TMPDIR_WORK/obj/native${tag}.${native_ext}"
      read -r -a NATIVE_FLAGS <<< "$cur_native_flags"
      # Absolutize relative -I paths (they are relative to the IR dir).
      fixed_flags=()
      for f in "${NATIVE_FLAGS[@]:-}"; do
        case "$f" in
          -I*)
            rel_inc="${f#-I}"
            if [ -n "$rel_inc" ] && [ "${rel_inc#/}" = "$rel_inc" ] && [ -d "$TMPDIR_WORK/ir/$rel_inc" ]; then
              fixed_flags+=("-I$TMPDIR_WORK/ir/$rel_inc")
            else
              fixed_flags+=("$f")
            fi
            ;;
          *) fixed_flags+=("$f") ;;
        esac
      done
      NATIVE_FLAGS=("${fixed_flags[@]:-}")
      if [ "$OS_KIND" = "windows" ]; then
        # clang with the manifest's own --target/-fms-runtime-lib flags,
        # plus the xwin SDK/CRT include dirs the stub C sources include.
        win_incs=()
        for d in "$XWIN_DIR/crt/include" "$XWIN_DIR/sdk/include/um" \
                 "$XWIN_DIR/sdk/include/shared" "$XWIN_DIR/sdk/include/ucrt"; do
          [ -d "$d" ] && win_incs+=("-I$d")
        done
        echo "==> [$SLUG] native (clang/windows): $src_rel"
        clang -c "${NATIVE_FLAGS[@]}" "${INC_FLAGS[@]}" "${win_incs[@]}" \
          -I"$(dirname "$src_path")" "$src_path" -o "$obj"
      else
        # zig cc encodes arch/OS/libc in -target; drop the manifest's
        # --target/-march/-mcpu (BLOOD_CPU=generic already made them
        # portable) and keep everything else (-O3, -std=c11, warnings).
        zig_flags=()
        for f in "${NATIVE_FLAGS[@]}"; do
          case "$f" in
            --target=*|-march=*|-mcpu=*) ;;
            "") ;;
            *) zig_flags+=("$f") ;;
          esac
        done
        echo "==> [$SLUG] native (zig cc -target $ZIG_TARGET): $src_rel"
        zig cc -target "$ZIG_TARGET" -c "${zig_flags[@]}" "${INC_FLAGS[@]}" "${DARWIN_INC_FLAGS[@]}" \
          -I"$(dirname "$src_path")" "$src_path" -o "$obj"
      fi
      NATIVE_OBJS+=("$obj")
      # Flags stay sticky for the next source in the same MANIFEST group.
      ;;
  esac
done < "$MANIFEST"
if [ "${#NATIVE_OBJS[@]}" -gt 0 ]; then
  echo "==> [$SLUG] compiled ${#NATIVE_OBJS[@]} native C object(s)"
fi

JOBS="$(nproc 2>/dev/null || echo 4)"

if [ "$OS_KIND" = "macos" ]; then
  # Merge shards with llvm-link (explicitly ordering 0000-* first so 0021-rt.ll inherits
  # the exact target datalayout) to avoid Mach-O x86_64 cross-shard subtraction relocations.
  FIRST_SHARD="$(ls "$TMPDIR_WORK/ir"/0000-*.ll | head -n 1)"
  OTHER_SHARDS=()
  for f in "$TMPDIR_WORK/ir"/*.ll; do
    if [ "$f" != "$FIRST_SHARD" ]; then
      OTHER_SHARDS+=("$f")
    fi
  done
  llvm-link "$FIRST_SHARD" "${OTHER_SHARDS[@]}" -o "$TMPDIR_WORK/merged.bc"
  MACOS_CFLAGS=()
  for f in "${MANIFEST_CFLAGS[@]}"; do
    case "$f" in
      --target=*) MACOS_CFLAGS+=("--target=${CLANG_MACOS_TARGET}") ;;
      *) MACOS_CFLAGS+=("$f") ;;
    esac
  done
  clang -c "${MACOS_CFLAGS[@]}" "$TMPDIR_WORK/merged.bc" -o "$TMPDIR_WORK/obj/merged.o"
  zig cc -target "$ZIG_TARGET" "$TMPDIR_WORK/obj/merged.o" "${NATIVE_OBJS[@]}" "${ARCHIVE_LIBS[@]}" \
    -o "$OUT" "${DARWIN_LINK_FLAGS[@]}"
  file "$OUT" | tee "$TMPDIR_WORK/file.txt"
  grep -qi "$EXPECT_FILE" "$TMPDIR_WORK/file.txt"
elif [ "$OS_KIND" = "linux" ]; then
  # Compile shards in parallel with clang -c (preserving MANIFEST.txt flags + -fPIC).
  export TMPDIR_WORK
  printf '%s\0' "$TMPDIR_WORK/ir"/*.ll | xargs -0 -I{} -P "$JOBS" \
    bash -c 'src="$1"; shift; base="$(basename "$src" .ll)"; clang -c -fPIC "$@" "$src" -o "$TMPDIR_WORK/obj/$base.o"' _ {} "${MANIFEST_CFLAGS[@]}"
  zig cc -target "$ZIG_TARGET" -fPIC -pie -s -Wl,--gc-sections "$TMPDIR_WORK/obj"/*.o \
    "${NATIVE_LIBS[@]}" "${ARCHIVE_LIBS[@]}" -o "$OUT" -lpthread -ldl -lm
  file "$OUT" | tee "$TMPDIR_WORK/file.txt"
  grep -qi "$EXPECT_FILE" "$TMPDIR_WORK/file.txt"
  # Verify glibc floor and absence of GLIBC_ABI_DT_RELR.
  readelf --version-info "$OUT" > "$TMPDIR_WORK/ver.txt"
  if grep -q 'GLIBC_ABI_DT_RELR' "$TMPDIR_WORK/ver.txt"; then
    echo "ERROR: $OUT depends on GLIBC_ABI_DT_RELR (breaks glibc < 2.36)" >&2
    exit 1
  fi
  max_glibc="$(grep -oE 'GLIBC_[0-9]+\.[0-9]+' "$TMPDIR_WORK/ver.txt" | sort -uV | tail -n 1 || true)"
  echo "==> [$SLUG] max glibc symbol version: ${max_glibc:-none}"
  if [ -n "$max_glibc" ]; then
    ver_num="${max_glibc#GLIBC_}"
    if [ "$(printf '%s\n%s\n' "$GLIBC_FLOOR" "$ver_num" | sort -V | tail -n 1)" != "$GLIBC_FLOOR" ]; then
      echo "ERROR: $OUT requires $max_glibc > declared floor GLIBC_$GLIBC_FLOOR" >&2
      exit 1
    fi
  fi
elif [ "$OS_KIND" = "linux-musl" ]; then
  # Compile shards in parallel with clang -c (preserving MANIFEST.txt flags) and link statically with musl.
  export TMPDIR_WORK
  printf '%s\0' "$TMPDIR_WORK/ir"/*.ll | xargs -0 -I{} -P "$JOBS" \
    bash -c 'src="$1"; shift; base="$(basename "$src" .ll)"; clang -c "$@" "$src" -o "$TMPDIR_WORK/obj/$base.o"' _ {} "${MANIFEST_CFLAGS[@]}"
  zig cc -target "$ZIG_TARGET" -static -s -Wl,--gc-sections "$TMPDIR_WORK/obj"/*.o \
    "${NATIVE_LIBS[@]}" "${ARCHIVE_LIBS[@]}" -o "$OUT"
  file "$OUT" | tee "$TMPDIR_WORK/file.txt"
  grep -qi "$EXPECT_FILE" "$TMPDIR_WORK/file.txt"
  grep -qi "statically linked" "$TMPDIR_WORK/file.txt"
  # Statically linked musl: no PT_INTERP / DT_NEEDED, hence zero glibc dependency.
  if readelf -d "$OUT" 2>/dev/null | grep -q 'NEEDED'; then
    echo "ERROR: $OUT has DT_NEEDED entries; musl target must be fully static" >&2
    readelf -d "$OUT" >&2
    exit 1
  fi
  echo "==> [$SLUG] verified static musl ELF (no DT_NEEDED / glibc dependency)"
elif [ "$OS_KIND" = "windows" ]; then
  # Compile shards in parallel with clang -c (preserving MANIFEST.txt flags including -fms-runtime-lib=dll).
  export TMPDIR_WORK
  printf '%s\0' "$TMPDIR_WORK/ir"/*.ll | xargs -0 -I{} -P "$JOBS" \
    bash -c 'src="$1"; shift; base="$(basename "$src" .ll)"; clang -c "$@" "$src" -o "$TMPDIR_WORK/obj/$base.obj"' _ {} "${MANIFEST_CFLAGS[@]}"
  printf '"%s"\n' "$TMPDIR_WORK/obj"/*.obj > "$TMPDIR_WORK/objects.rsp"
  lld-link \
    "/OUT:$OUT" \
    /Brepro \
    /NODEFAULTLIB:libcmt \
    /STACK:8388608 \
    /OPT:REF \
    /OPT:SAFEICF \
    /DEBUG:NONE \
    "/LIBPATH:$XWIN_DIR/crt/lib/$XWIN_ARCH" \
    "/LIBPATH:$XWIN_DIR/sdk/lib/um/$XWIN_ARCH" \
    "/LIBPATH:$XWIN_DIR/sdk/lib/ucrt/$XWIN_ARCH" \
    "@$TMPDIR_WORK/objects.rsp" \
    "${NATIVE_LIBS[@]}" \
    "${ARCHIVE_LIBS[@]}" \
    kernel32.lib \
    user32.lib \
    synchronization.lib \
    bcrypt.lib \
    ws2_32.lib \
    advapi32.lib \
    netapi32.lib \
    legacy_stdio_definitions.lib \
    msvcrt.lib \
    ucrt.lib \
    vcruntime.lib
  file "$OUT"
  llvm-readobj --file-headers "$OUT" | tee "$TMPDIR_WORK/pe.txt" | grep -q "$EXPECT_MACHINE"
  echo "==> [$SLUG] verified PE machine $EXPECT_MACHINE"
fi

echo "==> [$SLUG] OK -> $OUT"
