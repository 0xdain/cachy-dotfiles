#!/usr/bin/env bash
# Refresh explicit package lists from the current Arch/CachyOS machine.
# Default mode is a safe preview (--dry-run); --apply writes the four lists.
# This script never uses sudo and never modifies packages/optional-remove.txt.

set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
PACKAGES_DIR="$REPO_DIR/packages"
SNAPSHOT_DATE="$(date +%F)"

MODE="dry-run"
DRY_RUN_REQUESTED=0
APPLY_REQUESTED=0
WARNING_COUNT=0
TMP_FILE=""

usage() {
  cat <<'EOF'
Usage: scripts/refresh-lists.sh [--dry-run | --apply]

Read the current machine's explicit package selections (`pacman -Qqen` and
`pacman -Qqem`) and rebuild:
  packages/official.txt   portable Arch official packages
  packages/cachyos.txt    CachyOS-specific packages (existing entries + patterns)
  packages/zbook.txt      HP ZBook 15 G3 profile (existing entries + LTS kernel)
  packages/aur.txt        explicitly installed AUR packages

Existing clean header comments are regenerated with current counts and date,
and package entries are sorted. packages/optional-remove.txt is never touched.

Options:
  --dry-run   Preview diffs without modifying any file (default).
  --apply     Write the updated package lists.
  -h, --help  Show this help.

Newly installed packages that look CachyOS- or hardware-specific but are not
recognized are clearly warned about before being placed in official.txt. To
keep a package in cachyos.txt or zbook.txt, add it to that file, then re-run
this script. No sudo is required.
EOF
}

log() {
  printf '%s\n' "$*"
}

warn() {
  WARNING_COUNT=$((WARNING_COUNT + 1))
  printf 'warning: %s\n' "$*" >&2
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

cleanup() {
  if [[ -n ${TMP_FILE:-} && -f $TMP_FILE ]]; then
    rm -f -- "$TMP_FILE"
  fi
}
trap cleanup EXIT

while (($# > 0)); do
  case "$1" in
    --dry-run) DRY_RUN_REQUESTED=1 ;;
    --apply) APPLY_REQUESTED=1 ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if ((DRY_RUN_REQUESTED && APPLY_REQUESTED)); then
  die "--dry-run and --apply cannot be combined"
fi
if ((APPLY_REQUESTED)); then
  MODE="apply"
fi

command -v pacman >/dev/null 2>&1 || die "pacman not found; run refresh-lists.sh on the Arch/CachyOS machine being exported"
[[ -d $PACKAGES_DIR ]] || die "missing packages directory: $PACKAGES_DIR"

read_package_list() {
  local file="$1"
  local raw=""

  [[ -r $file ]] || return 0
  while IFS= read -r raw || [[ -n $raw ]]; do
    raw="${raw%%#*}"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    [[ -z $raw ]] && continue
    if [[ ! $raw =~ ^[a-z0-9@._+-]+$ ]]; then
      warn "ignoring invalid entry '$raw' in packages/${file##*/}"
      continue
    fi
    printf '%s\n' "$raw"
  done < "$file"
}

is_zbook_name() {
  case "$1" in
    linux-cachyos-lts*) return 0 ;;
    *) return 1 ;;
  esac
}

is_cachyos_name() {
  case "$1" in
    cachy-*|cachyos-*|chwd|grub-hook|scx-*|ananicy-cpp|linux-cachyos*) return 0 ;;
    *) return 1 ;;
  esac
}

looks_hardware_or_cachyos() {
  local pkg="$1"

  if [[ $pkg =~ (^|[-])(cachy|cachyos|chwd|scx|ananicy)([-]|$) ]]; then
    return 0
  fi
  if [[ $pkg =~ (^|[-])(nvidia|nouveau|intel|amd|amdgpu|radeon)([-]|$) ]]; then
    return 0
  fi
  if [[ $pkg =~ (^|[-])(dkms|ucode|firmware|driver|drivers|cuda|rocm|opencl)([-]|$) ]]; then
    return 0
  fi
  case "$pkg" in
    linux-*|lib32-vulkan-*|vulkan-*|mesa|mesa-*) return 0 ;;
  esac
  return 1
}

print_packages() {
  local pkg=""
  for pkg in "$@"; do
    printf '%s\n' "$pkg"
  done
}

print_header() {
  local header="$1"
  local count="$2"

  header="${header//@DATE@/${SNAPSHOT_DATE}}"
  header="${header//@COUNT@/${count}}"
  printf '%s\n\n' "$header"
}

render_official() {
  local count="$1"
  shift
  local header=""

  header="$(cat <<'EOF'
# Portable official-repository packages explicitly installed on the source
# machine (`pacman -Qqen`, @DATE@), excluding CachyOS-only packages
# (cachyos.txt) and the HP ZBook 15 G3 hardware profile (zbook.txt).
#
# @COUNT@ packages. Each one is available from the official Arch repositories
# (core, extra, or multilib), so this list is safe to use on vanilla Arch with
# `--vanilla-arch`. Enable the [multilib] repository on vanilla Arch before
# installing (needed for lib32-vulkan-icd-loader).
#
# Related lists:
#   cachyos.txt           CachyOS-specific packages (skipped with --vanilla-arch)
#   zbook.txt             HP ZBook 15 G3 profile (installed only with --zbook)
#   aur.txt               explicitly installed AUR packages
#   optional-remove.txt   opt-in bloat-removal candidates
#
# Lines starting with '#' and blank lines are ignored by bootstrap.sh.
EOF
)"
  print_header "$header" "$count"
  print_packages "$@"
}

render_cachyos() {
  local count="$1"
  shift
  local header=""

  header="$(cat <<'EOF'
# CachyOS-specific packages explicitly installed on the source machine
# (part of `pacman -Qqen`, @DATE@).
#
# Installed by default on CachyOS. Skipped when bootstrap.sh is run with
# `--vanilla-arch`, so only portable official.txt packages remain.
#
# @COUNT@ packages. Notes:
#   - linux-cachyos and its headers are the default CachyOS kernel. The LTS
#     fallback kernel lives in zbook.txt and is installed only with --zbook.
#   - ananicy-cpp, cachyos-ananicy-rules and scx-* are dependencies of
#     cachyos-settings / cachyos-kernel-manager rather than explicit packages,
#     so they are pulled in automatically and are not listed here.
#   - grub-hook is a CachyOS package (not in the official Arch repositories).
#
# Lines starting with '#' and blank lines are ignored by bootstrap.sh.
EOF
)"
  print_header "$header" "$count"
  print_packages "$@"
}

render_zbook() {
  local count="$1"
  shift
  local header=""

  header="$(cat <<'EOF'
# HP ZBook 15 G3 hardware profile (part of `pacman -Qqen`, @DATE@).
#
# Installed ONLY when bootstrap.sh is run with `--zbook` (and never with
# `--vanilla-arch`). bootstrap.sh checks the DMI product name before installing.
# @COUNT@ packages.
#
# Includes:
#   - NVIDIA 580xx legacy DKMS stack (open kernel modules are not used on this
#     Maxwell/Pascal-generation GPU)
#   - Intel CPU microcode and Intel graphics/audio support
#   - linux-cachyos-lts + headers as the fallback kernel for DKMS
#
# A future AMD desktop should omit --zbook and add `amd-ucode` plus its own
# GPU driver packages instead.
#
# Lines starting with '#' and blank lines are ignored by bootstrap.sh.
EOF
)"
  print_header "$header" "$count"
  print_packages "$@"
}

render_aur() {
  local count="$1"
  shift
  local header=""

  header="$(cat <<'EOF'
# AUR packages explicitly installed on the source machine
# (`pacman -Qqem`, @DATE@). @COUNT@ packages.
#
# yay-bin:
#   The AUR helper itself. It cannot install itself, so if `yay` is missing
#   bootstrap.sh clones yay-bin into a temporary directory under /tmp, runs
#   `makepkg -si`, cleans up the temporary directory, and skips yay-bin in the
#   `yay -S --needed --aur` call below.
#
# google-chrome:
#   Installed with the other non-helper entries via `yay -S --needed --aur`.
#
# Lines starting with '#' and blank lines are ignored by bootstrap.sh.
EOF
)"
  print_header "$header" "$count"
  print_packages "$@"
}

write_list_atomic() {
  local target="$1"
  local content="$2"

  TMP_FILE="$(mktemp "$PACKAGES_DIR/.refresh-lists.XXXXXX")"
  printf '%s\n' "$content" > "$TMP_FILE"
  chmod 0644 -- "$TMP_FILE"
  mv -- "$TMP_FILE" "$target"
  TMP_FILE=""
}

process_list() {
  local name="$1"
  local content="$2"
  local count="$3"
  local file="$PACKAGES_DIR/$name"
  local old_content=""

  [[ -r $file ]] || die "missing package list: packages/$name"
  old_content="$(<"$file")"

  if [[ $content == "$old_content" ]]; then
    log "unchanged: packages/$name ($count entries)"
    return 0
  fi

  if [[ $MODE == "dry-run" ]]; then
    log "would update: packages/$name ($count entries)"
    diff -u --label "a/packages/$name" --label "b/packages/$name" "$file" <(printf '%s\n' "$content") || true
  else
    write_list_atomic "$file" "$content"
    log "updated: packages/$name ($count entries)"
  fi
}

# Existing list entries count as known classifications, so manually moving a
# package to cachyos.txt or zbook.txt is preserved on the next refresh.
declare -A KNOWN_CACHYOS=()
declare -A KNOWN_ZBOOK=()
declare -A KNOWN_OFFICIAL=()

while IFS= read -r pkg; do
  KNOWN_CACHYOS["$pkg"]=1
done < <(read_package_list "$PACKAGES_DIR/cachyos.txt")

while IFS= read -r pkg; do
  KNOWN_ZBOOK["$pkg"]=1
done < <(read_package_list "$PACKAGES_DIR/zbook.txt")

while IFS= read -r pkg; do
  KNOWN_OFFICIAL["$pkg"]=1
done < <(read_package_list "$PACKAGES_DIR/official.txt")

installed_official_raw=""
installed_aur_raw=""
if ! installed_official_raw="$(pacman -Qqen)"; then
  die "failed to read explicit official packages with 'pacman -Qqen'"
fi
if ! installed_aur_raw="$(pacman -Qqem)"; then
  die "failed to read explicit AUR packages with 'pacman -Qqem'"
fi
[[ -n $installed_official_raw ]] || die "'pacman -Qqen' returned no packages; refusing to update package lists"

installed_official=()
installed_aur=()
mapfile -t installed_official < <(printf '%s\n' "$installed_official_raw" | LC_ALL=C sort)
if [[ -n $installed_aur_raw ]]; then
  mapfile -t installed_aur < <(printf '%s\n' "$installed_aur_raw" | LC_ALL=C sort)
fi

if [[ $MODE == "dry-run" ]]; then
  log "refresh-lists dry run (no files will be modified; use --apply to write):"
else
  log "refresh-lists apply (writing packages/*.txt):"
fi
log "Installed explicit official packages: ${#installed_official[@]}; AUR packages: ${#installed_aur[@]}"

official_pkgs=()
cachyos_pkgs=()
zbook_pkgs=()

for pkg in "${installed_official[@]}"; do
  if [[ ! $pkg =~ ^[a-z0-9@._+-]+$ ]]; then
    die "unexpected package name from 'pacman -Qqen': '$pkg'"
  fi

  if [[ -n ${KNOWN_ZBOOK["$pkg"]+x} ]] || is_zbook_name "$pkg"; then
    zbook_pkgs+=("$pkg")
  elif [[ -n ${KNOWN_CACHYOS["$pkg"]+x} ]] || is_cachyos_name "$pkg"; then
    cachyos_pkgs+=("$pkg")
  else
    if [[ -z ${KNOWN_OFFICIAL["$pkg"]+x} ]] && looks_hardware_or_cachyos "$pkg"; then
      warn "new package '$pkg' looks CachyOS/hardware-specific; it was placed in packages/official.txt. Review it before using --vanilla-arch or --zbook (move it to cachyos.txt or zbook.txt if appropriate)."
    fi
    official_pkgs+=("$pkg")
  fi
done

for pkg in "${installed_aur[@]}"; do
  if [[ ! $pkg =~ ^[a-z0-9@._+-]+$ ]]; then
    die "unexpected package name from 'pacman -Qqem': '$pkg'"
  fi
done

official_content="$(render_official "${#official_pkgs[@]}" "${official_pkgs[@]}")"
cachyos_content="$(render_cachyos "${#cachyos_pkgs[@]}" "${cachyos_pkgs[@]}")"
zbook_content="$(render_zbook "${#zbook_pkgs[@]}" "${zbook_pkgs[@]}")"
aur_content="$(render_aur "${#installed_aur[@]}" "${installed_aur[@]}")"

process_list "official.txt" "$official_content" "${#official_pkgs[@]}"
process_list "cachyos.txt" "$cachyos_content" "${#cachyos_pkgs[@]}"
process_list "zbook.txt" "$zbook_content" "${#zbook_pkgs[@]}"
process_list "aur.txt" "$aur_content" "${#installed_aur[@]}"

if ((WARNING_COUNT > 0)); then
  log "Review the $WARNING_COUNT warning(s) above before committing."
fi

if [[ $MODE == "dry-run" ]]; then
  log "Dry run complete: no files were modified. Run with --apply to write changes."
else
  log "Refresh complete."
fi
