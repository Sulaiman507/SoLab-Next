#!/usr/bin/env bash
# Download Termux PRoot (and its shared-library deps) for Android jniLibs.
#
# History of Termux package rolls (each roll used to break the build until
# a human updated the pins below and regenerated all 12 checksums):
#   OpenMinis pinned proot 5.1.107-70  -> rolled off the pool
#   5.1.107.92 + libtalloc 2.4.3       -> rolled off the pool (2026-11-22)
#   5.1.107.102 + libtalloc 2.5.0      -> current as of 2026-11-25
#
# Behavior since Build M3 (2026-11-25):
#   - Versions are AUTO-DISCOVERED from the Termux apt Packages index
#     (binary-aarch64) at run time — a roll no longer breaks the build.
#     The pinned values below are only FALLBACKS, used if the index cannot
#     be fetched, and env overrides (PROOT_VERSION etc.) still win.
#   - arm64-v8a ONLY. The APK ships arm64 only (CMake abiFilters, and
#     build-stable-44.yml builds --target-platform android-arm64), so the
#     old armeabi-v7a / x86_64 fetches — and a roll in those unused ABIs
#     breaking the build — are gone.
#   - Integrity is verified against the Packages index itself: each .deb's
#     SHA256 from the index is checked before extraction. The old static
#     tool/proot_checksums.txt gate (12 hashes, 3 ABIs) is superseded; the
#     file is now a regenerated arm64-only RECORD of the .so files actually
#     fetched (rewritten on every successful run). Pinned/fallback runs with
#     no index SHA256 still verify the final .so files against that record.
#
# Layout written:
#   android/app/src/main/jniLibs/arm64-v8a/libproot_exec.so
#   android/app/src/main/jniLibs/arm64-v8a/libproot_loader.so
#   android/app/src/main/jniLibs/arm64-v8a/libtalloc.so
#   android/app/src/main/jniLibs/arm64-v8a/libandroid-shmem.so
#
# Usage: ./tool/fetch_proot.sh
#   Env overrides: PROOT_VERSION, TALLOC_VERSION, SHMEM_VERSION,
#   TERMUX_APT_ROOT, TERMUX_POOL, PACKAGES_INDEX_URL.

set -euo pipefail

for need in python3 curl tar gzip; do
  if ! command -v "$need" >/dev/null 2>&1; then
    echo "error: required tool missing: $need" >&2
    exit 1
  fi
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CHECKSUMS_FILE="$SCRIPT_DIR/proot_checksums.txt"
JNI_LIBS="$REPO_ROOT/android/app/src/main/jniLibs"

TERMUX_APT_ROOT="${TERMUX_APT_ROOT:-https://packages.termux.dev/apt/termux-main}"
TERMUX_POOL="${TERMUX_POOL:-$TERMUX_APT_ROOT/pool/main}"
PACKAGES_INDEX_URL="${PACKAGES_INDEX_URL:-$TERMUX_APT_ROOT/dists/stable/main/binary-aarch64/Packages.gz}"

# Last-known-good versions. FALLBACKS ONLY: used when the Packages index
# cannot be fetched, or when explicitly overridden via env vars.
# (Previously these were hard pins — the only source of truth — which is
# exactly what broke on every Termux roll.)
FALLBACK_PROOT_VERSION="5.1.107.102"
FALLBACK_TALLOC_VERSION="2.5.0"
FALLBACK_SHMEM_VERSION="0.7"

# Shipped ABI only (was: arm:armeabi-v7a, aarch64:arm64-v8a, x86_64:x86_64).
ABIS=(
  "aarch64:arm64-v8a"
)

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

# macOS / BSD `ar` rejects Debian members named `data.tar.xz/` (trailing
# slash). Parse the SysV archive in Python instead.
extract_ar() {
  local deb="$1"
  local dest="$2"
  python3 - "$deb" "$dest" <<'PY'
import sys
from pathlib import Path

deb = Path(sys.argv[1])
dest = Path(sys.argv[2])
dest.mkdir(parents=True, exist_ok=True)
data = deb.read_bytes()
if data[:8] != b"!<arch>\n":
    raise SystemExit(f"not an ar archive: {deb}")
offset = 8
while offset + 60 <= len(data):
    header = data[offset : offset + 60]
    offset += 60
    raw_name = header[0:16].decode("ascii", "replace").strip()
    size = int(header[48:58].decode("ascii").strip())
    payload = data[offset : offset + size]
    offset += size + (size % 2)
    if raw_name.startswith("#1/"):
        name_len = int(raw_name[3:])
        raw_name = payload[:name_len].decode("ascii", "replace").rstrip("\x00")
        payload = payload[name_len:]
    name = raw_name.rstrip("/").split("/")[-1]
    if not name:
        continue
    (dest / name).write_bytes(payload)
PY
}

extract_deb() {
  local deb="$1"
  local dest="$2"
  mkdir -p "$dest"
  extract_ar "$deb" "$dest"
  (
    cd "$dest"
    local data=""
    if [[ -f data.tar.xz ]]; then
      data=data.tar.xz
    elif [[ -f data.tar.gz ]]; then
      data=data.tar.gz
    elif [[ -f data.tar.zst ]]; then
      if ! command -v zstd >/dev/null 2>&1; then
        echo "error: $deb contains data.tar.zst but zstd is not installed" >&2
        exit 1
      fi
      zstd -d data.tar.zst -o data.tar
      data=data.tar
    elif [[ -f data.tar ]]; then
      data=data.tar
    else
      echo "error: no data.tar* in $deb" >&2
      ls -la
      exit 1
    fi
    tar xf "$data"
  )
}

find_regular_file() {
  local root="$1"
  shift
  local name
  for name in "$@"; do
    local found
    found="$(find "$root" -type f -name "$name" ! -name '*32' | head -n 1 || true)"
    if [[ -n "$found" ]]; then
      echo "$found"
      return 0
    fi
  done
  return 1
}

copy_elf() {
  local src="$1"
  local dest="$2"
  mkdir -p "$(dirname "$dest")"
  # Follow a symlink to the real ELF so AGP packages a file, not a link.
  cp -f "$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$src")" "$dest"
  chmod 755 "$dest"
}

verify_deb() {
  local deb="$1" expected="$2" label="$3"
  if [[ -z "$expected" ]]; then
    echo "warning: no index SHA256 for $label — skipping .deb verification" >&2
    echo "  (final .so files will still be checked against $CHECKSUMS_FILE)" >&2
    return 0
  fi
  local actual
  actual="$(sha256_of "$deb")"
  if [[ "$actual" != "$expected" ]]; then
    echo "error: SHA256 mismatch for $label (.deb from Termux index)" >&2
    echo "  expected: $expected" >&2
    echo "  actual:   $actual" >&2
    exit 1
  fi
  echo "  sha256 OK ($label)"
}

# arm64-only record gate, used only for pinned/fallback runs whose .deb
# SHA256 is not in the index. Lines for other ABIs (if any linger in an old
# copy of the file) are ignored.
verify_checksums() {
  if [[ ! -f "$CHECKSUMS_FILE" ]]; then
    echo "error: checksum file missing: $CHECKSUMS_FILE" >&2
    echo "  Refusing to accept unverified binaries. Commit tool/proot_checksums.txt." >&2
    exit 1
  fi
  echo "Verifying arm64-v8a entries in $CHECKSUMS_FILE"
  local hash path actual found=0
  while read -r hash path; do
    [[ -z "${hash:-}" || "$hash" == \#* ]] && continue
    [[ "$path" != *"/arm64-v8a/"* ]] && continue
    found=1
    if [[ ! -f "$REPO_ROOT/$path" ]]; then
      echo "error: checksum path missing: $path" >&2
      exit 1
    fi
    actual="$(sha256_of "$REPO_ROOT/$path")"
    if [[ "$actual" != "$hash" ]]; then
      echo "error: checksum mismatch for $path" >&2
      echo "  expected: $hash" >&2
      echo "  actual:   $actual" >&2
      exit 1
    fi
  done < "$CHECKSUMS_FILE"
  if [[ "$found" -eq 0 ]]; then
    echo "error: no arm64-v8a entries in $CHECKSUMS_FILE" >&2
    exit 1
  fi
}

# Rewrite the checksums file as an arm64-only record of what was fetched.
record_checksums() {
  local proot_v="$1" talloc_v="$2" shmem_v="$3"
  {
    echo "# sha256  path-relative-to-repo-root"
    echo "# arm64-v8a ONLY (Build M3: other ABIs are not fetched)."
    echo "# Regenerated by tool/fetch_proot.sh on every successful run."
    echo "# Termux proot $proot_v, libtalloc $talloc_v, libandroid-shmem $shmem_v"
    for so in libproot_exec.so libproot_loader.so libtalloc.so libandroid-shmem.so; do
      echo "$(sha256_of "$JNI_LIBS/arm64-v8a/$so")  android/app/src/main/jniLibs/arm64-v8a/$so"
    done
  } > "$CHECKSUMS_FILE"
}

TMPDIR_FETCH="$(mktemp -d "${TMPDIR:-/tmp}/kelivo-proot.XXXXXX")"
cleanup() { rm -rf "$TMPDIR_FETCH"; }
trap cleanup EXIT

# --- Step 1: fetch + parse the aarch64 Packages index (best effort). ---
INDEX_TSV="$TMPDIR_FETCH/index.tsv"
INDEX_OK=0
echo "Fetching Termux package index (aarch64)..."
echo "Index: $PACKAGES_INDEX_URL"
if curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors \
    -o "$TMPDIR_FETCH/Packages.gz" "$PACKAGES_INDEX_URL"; then
  if gzip -dc "$TMPDIR_FETCH/Packages.gz" | python3 -c '
import sys
want = {"proot", "libtalloc", "libandroid-shmem"}
cur = None
fields = {}
for line in sys.stdin:
    line = line.rstrip("\n")
    if line.startswith("Package: "):
        cur = line[9:].strip()
        fields = {}
    elif cur in want and line.startswith(("Version: ", "Filename: ", "SHA256: ")):
        k, _, v = line.partition(": ")
        fields[k] = v
    elif line == "":
        if cur in want and {"Version", "Filename", "SHA256"} <= fields.keys():
            print("\t".join([cur, fields["Version"], fields["Filename"], fields["SHA256"]]))
        cur = None
' > "$INDEX_TSV" && [[ -s "$INDEX_TSV" ]]; then
    INDEX_OK=1
    echo "Index OK:"
    while IFS=$'\t' read -r pkg ver _file _sha; do
      echo "  $pkg $ver"
    done < "$INDEX_TSV"
  else
    echo "warning: could not parse Packages index — falling back to last-known versions" >&2
  fi
else
  echo "warning: could not fetch Packages index — falling back to last-known versions" >&2
fi

# --- Step 2: resolve version + filename + SHA256 per package. ---
# Prints "<version>\t<filename>\t<sha256>" (sha256 empty when unknown).
resolve_pkg() {
  local pkg="$1" env_version="$2" fallback_version="$3" pool_dir="$4"
  local version filename sha256=""
  if [[ -n "$env_version" ]]; then
    version="$env_version"
    echo "  $pkg: pinned via env to $version" >&2
  elif [[ "$INDEX_OK" -eq 1 ]]; then
    version="$(awk -F'\t' -v p="$pkg" '$1 == p {print $2}' "$INDEX_TSV")"
    echo "  $pkg: auto-discovered $version from Packages index" >&2
  else
    version="$fallback_version"
    echo "  $pkg: index unavailable, fallback to last-known $version" >&2
  fi
  if [[ "$INDEX_OK" -eq 1 ]]; then
    # Index lists exactly one (latest) version per package.
    local idx_version idx_file idx_sha
    idx_version="$(awk -F'\t' -v p="$pkg" '$1 == p {print $2}' "$INDEX_TSV")"
    if [[ "$idx_version" == "$version" ]]; then
      idx_file="$(awk -F'\t' -v p="$pkg" '$1 == p {print $3}' "$INDEX_TSV")"
      idx_sha="$(awk -F'\t' -v p="$pkg" '$1 == p {print $4}' "$INDEX_TSV")"
      filename="$idx_file"
      sha256="$idx_sha"
    fi
  fi
  if [[ -z "${filename:-}" ]]; then
    # Pinned / fallback version not in the index: construct the pool path
    # the old way. (The caller re-derives the .so-check need below, since
    # this function runs in a command substitution / subshell.)
    filename="pool/main/$pool_dir/${pkg}_${version}_aarch64.deb"
  fi
  printf '%s\t%s\t%s\n' "$version" "$filename" "$sha256"
}

echo "Resolving versions..."
PROOT_RESOLVED="$(resolve_pkg proot "${PROOT_VERSION:-}" "$FALLBACK_PROOT_VERSION" "p/proot")"
TALLOC_RESOLVED="$(resolve_pkg libtalloc "${TALLOC_VERSION:-}" "$FALLBACK_TALLOC_VERSION" "libt/libtalloc")"
SHMEM_RESOLVED="$(resolve_pkg libandroid-shmem "${SHMEM_VERSION:-}" "$FALLBACK_SHMEM_VERSION" "liba/libandroid-shmem")"

PROOT_VERSION="$(cut -f1 <<<"$PROOT_RESOLVED")"
PROOT_FILE="$(cut -f2 <<<"$PROOT_RESOLVED")"
PROOT_SHA="$(cut -f3 <<<"$PROOT_RESOLVED")"
TALLOC_VERSION="$(cut -f1 <<<"$TALLOC_RESOLVED")"
TALLOC_FILE="$(cut -f2 <<<"$TALLOC_RESOLVED")"
TALLOC_SHA="$(cut -f3 <<<"$TALLOC_RESOLVED")"
SHMEM_VERSION="$(cut -f1 <<<"$SHMEM_RESOLVED")"
SHMEM_FILE="$(cut -f2 <<<"$SHMEM_RESOLVED")"
SHMEM_SHA="$(cut -f3 <<<"$SHMEM_RESOLVED")"

# resolve_pkg runs in a command substitution (subshell), so derive the
# .so-check need here instead: any package whose resolved version is NOT
# the indexed one has no index SHA256, so its final .so files get checked
# against the arm64 record in tool/proot_checksums.txt.
SO_CHECK_NEEDED=0
if [[ "$INDEX_OK" -eq 0 ]]; then
  SO_CHECK_NEEDED=1
else
  for pair in "proot:$PROOT_VERSION" "libtalloc:$TALLOC_VERSION" "libandroid-shmem:$SHMEM_VERSION"; do
    pkg="${pair%%:*}"; ver="${pair##*:}"
    idx="$(awk -F'\t' -v p="$pkg" '$1 == p {print $2}' "$INDEX_TSV")"
    [[ "$idx" != "$ver" ]] && SO_CHECK_NEEDED=1
  done
fi

echo ""
echo "Fetching Termux proot ${PROOT_VERSION} (+ libtalloc ${TALLOC_VERSION}, libandroid-shmem ${SHMEM_VERSION}) — arm64-v8a only"
echo "Pool: $TERMUX_POOL"

for pair in "${ABIS[@]}"; do
  termux_arch="${pair%%:*}"
  android_abi="${pair##*:}"
  dest_dir="$JNI_LIBS/$android_abi"
  mkdir -p "$dest_dir"

  work="$TMPDIR_FETCH/$termux_arch"
  mkdir -p "$work"

  echo ""
  echo "== ${termux_arch} → ${android_abi} =="

  curl -fSL --retry 5 --retry-delay 2 --retry-all-errors -o "$work/proot.deb" \
    "${TERMUX_APT_ROOT}/${PROOT_FILE}"
  verify_deb "$work/proot.deb" "$PROOT_SHA" "proot $PROOT_VERSION"
  curl -fSL --retry 5 --retry-delay 2 --retry-all-errors -o "$work/talloc.deb" \
    "${TERMUX_APT_ROOT}/${TALLOC_FILE}"
  verify_deb "$work/talloc.deb" "$TALLOC_SHA" "libtalloc $TALLOC_VERSION"
  curl -fSL --retry 5 --retry-delay 2 --retry-all-errors -o "$work/shmem.deb" \
    "${TERMUX_APT_ROOT}/${SHMEM_FILE}"
  verify_deb "$work/shmem.deb" "$SHMEM_SHA" "libandroid-shmem $SHMEM_VERSION"

  extract_deb "$work/proot.deb" "$work/proot"
  extract_deb "$work/talloc.deb" "$work/talloc"
  extract_deb "$work/shmem.deb" "$work/shmem"

  proot_bin="$(find_regular_file "$work/proot" proot)" \
    || { echo "error: proot binary missing from deb" >&2; find "$work/proot" -type f; exit 1; }
  loader_bin="$(find_regular_file "$work/proot" loader)" \
    || { echo "error: proot loader missing from deb" >&2; find "$work/proot" -type f; exit 1; }
  talloc_bin="$(find_regular_file "$work/talloc" 'libtalloc.so.2.*' 'libtalloc.so.2' 'libtalloc.so')" \
    || { echo "error: libtalloc missing from deb" >&2; find "$work/talloc" -type f; exit 1; }
  shmem_bin="$(find_regular_file "$work/shmem" 'libandroid-shmem.so')" \
    || { echo "error: libandroid-shmem missing from deb" >&2; find "$work/shmem" -type f; exit 1; }

  copy_elf "$proot_bin" "$dest_dir/libproot_exec.so"
  copy_elf "$loader_bin" "$dest_dir/libproot_loader.so"
  copy_elf "$talloc_bin" "$dest_dir/libtalloc.so"
  copy_elf "$shmem_bin" "$dest_dir/libandroid-shmem.so"

  for so in libproot_exec.so libproot_loader.so libtalloc.so libandroid-shmem.so; do
    path="$dest_dir/$so"
    if [[ ! -f "$path" || ! -s "$path" ]]; then
      echo "error: missing or empty $path after extract" >&2
      exit 1
    fi
    if command -v file >/dev/null 2>&1; then
      echo "  $(file "$path")"
    fi
    echo "  sha256 $(sha256_of "$path")  ${android_abi}/${so}"
  done
done

echo ""
echo "Checking required binaries exist"
for pair in "${ABIS[@]}"; do
  android_abi="${pair##*:}"
  for so in libproot_exec.so libproot_loader.so libtalloc.so libandroid-shmem.so; do
    path="$JNI_LIBS/$android_abi/$so"
    if [[ ! -f "$path" || ! -s "$path" ]]; then
      echo "error: required binary missing: $path" >&2
      exit 1
    fi
  done
done

echo ""
if [[ "$SO_CHECK_NEEDED" -eq 1 ]]; then
  # Pinned/fallback run: .deb SHA256 was unavailable, so the pre-existing
  # arm64 record is the integrity gate.
  verify_checksums
  echo "Checksums match $CHECKSUMS_FILE"
else
  echo ".deb files verified against the Termux Packages index; skipping static record check"
fi
record_checksums "$PROOT_VERSION" "$TALLOC_VERSION" "$SHMEM_VERSION"
echo "Record updated: $CHECKSUMS_FILE (arm64-v8a only)"

echo ""
echo "Done. Binaries are local-only (gitignored). NOTICE lives at:"
echo "  $JNI_LIBS/NOTICE"
