#!/usr/bin/env bash
# Read-only verification for the optional HP ZBook 15 G3 hardware profile.
# Run after ./bootstrap.sh --zbook (and again after rebooting).

set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
FAILURES=0

usage() {
  cat <<'EOF'
Usage: scripts/zbook-check.sh

Read-only checks for the HP ZBook 15 G3 profile:
  - DMI product name is HP ZBook 15 G3
  - every package in packages/zbook.txt is installed
  - dkms status is shown, with NVIDIA installed for both linux-cachyos and
    linux-cachyos-lts kernels
No changes are made and sudo is not required.
EOF
}

pass() {
  printf 'PASS: %s\n' "$*"
}

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  FAILURES=$((FAILURES + 1))
}

if (($# > 1)); then
  usage >&2
  printf 'error: too many arguments\n' >&2
  exit 2
fi
if (($# == 1)); then
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      printf 'error: unknown argument: %s\n' "$1" >&2
      exit 2
      ;;
  esac
fi

# 1. Hardware identity
product_file="/sys/class/dmi/id/product_name"
product=""
[[ -r $product_file ]] && product="$(<"$product_file")"
if [[ $product == "HP ZBook 15 G3" ]]; then
  pass "hardware is HP ZBook 15 G3"
else
  fail "expected DMI product 'HP ZBook 15 G3', detected '${product:-unknown}'"
fi

# 2. Packages listed in the ZBook profile
pkg_file="$REPO_DIR/packages/zbook.txt"
missing=()
if [[ ! -r $pkg_file ]]; then
  fail "missing package list: packages/zbook.txt"
else
  while IFS= read -r raw || [[ -n $raw ]]; do
    raw="${raw%%#*}"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    [[ -z $raw ]] && continue
    if [[ ! $raw =~ ^[a-z0-9@._+-]+$ ]]; then
      fail "invalid package entry '$raw' in packages/zbook.txt"
      continue
    fi
    if ! pacman -Q "$raw" >/dev/null 2>&1; then
      missing+=("$raw")
    fi
  done < "$pkg_file"

  if ((${#missing[@]} == 0)); then
    pass "all packages in packages/zbook.txt are installed"
  else
    fail "missing packages from packages/zbook.txt: ${missing[*]}"
  fi
fi

for pkg in nvidia-580xx-dkms linux-cachyos-lts linux-cachyos-lts-headers; do
  if pkg_info="$(pacman -Q "$pkg" 2>/dev/null)"; then
    pass "installed: $pkg_info"
  else
    fail "required package is not installed: $pkg"
  fi
done

# 3. DKMS status for the installed CachyOS kernels
dkms_output=""
if ! command -v dkms >/dev/null 2>&1; then
  fail "dkms command not found"
else
  dkms_output="$(dkms status 2>&1 || true)"
  printf '%s\n' '--- dkms status ---'
  if [[ -n $dkms_output ]]; then
    printf '%s\n' "$dkms_output"
  else
    printf '%s\n' '(no output)'
  fi
  printf '%s\n' '-------------------'
fi

if [[ -n $dkms_output ]]; then
  for kernel_pkgbase in linux-cachyos linux-cachyos-lts; do
    releases=()
    for pkgbase_file in /usr/lib/modules/*/pkgbase; do
      [[ -r $pkgbase_file ]] || continue
      IFS= read -r installed_pkgbase < "$pkgbase_file" || true
      if [[ $installed_pkgbase == "$kernel_pkgbase" ]]; then
        module_dir="$(dirname -- "$pkgbase_file")"
        releases+=("$(basename -- "$module_dir")")
      fi
    done

    if ((${#releases[@]} == 0)); then
      fail "no installed kernel modules found for $kernel_pkgbase"
      continue
    fi

    for release in "${releases[@]}"; do
      nvidia_installed=0
      while IFS= read -r line; do
        if [[ $line == nvidia/* && $line == *", $release,"* && $line == *": installed"* ]]; then
          nvidia_installed=1
          break
        fi
      done <<<"$dkms_output"

      if ((nvidia_installed)); then
        pass "NVIDIA DKMS module installed for $release"
      else
        fail "NVIDIA DKMS module is not installed for $release (expected an 'nvidia/...: installed' line in dkms status)"
      fi
    done
  done
fi

if ((FAILURES > 0)); then
  printf '\n%d ZBook check(s) failed. No changes were made.\n' "$FAILURES" >&2
  printf '%s\n' 'If packages were just installed or a kernel was updated, reboot first and run: ./scripts/zbook-check.sh' >&2
  exit 1
fi

printf '\nAll ZBook checks passed.\n'
