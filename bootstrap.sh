#!/usr/bin/env bash
# Safe, beginner-friendly bootstrap for this CachyOS/Arch GNOME dotfiles repo.
# Run as your normal user. sudo is invoked only for pacman/makepkg operations.

set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
YAY_BUILD_DIR=""

DRY_RUN=0
ZBOOK=0
VANILLA_ARCH=0
NO_PACKAGES=0
REMOVE_BLOAT=0

usage() {
  cat <<'EOF'
Usage: ./bootstrap.sh [OPTIONS]

Recreate the tracked environment from this repository. Run as your normal user;
sudo is invoked only for the package-manager steps and never during --dry-run.

Options:
  --dry-run         Show every planned action without changing files, packages,
                    or GSettings, and without invoking sudo.
  --zbook           Also install the HP ZBook 15 G3 hardware profile
                    (packages/zbook.txt) and run scripts/zbook-check.sh.
                    Requires DMI product name "HP ZBook 15 G3".
                    Cannot be combined with --vanilla-arch.
  --vanilla-arch    Skip packages/cachyos.txt (CachyOS-only packages). Intended
                    for vanilla Arch; packages/official.txt stays portable.
                    Before installing, checks that lib32-vulkan-icd-loader is
                    resolvable (requires [multilib] in /etc/pacman.conf).
  --no-packages     Skip all package installation and removal; only link the
                    tracked dotfiles and apply GNOME settings.
  --remove-bloat    Also remove currently installed packages listed in
                    packages/optional-remove.txt. Off by default and never uses
                    --noconfirm. Cannot be combined with --no-packages.
  -h, --help        Show this help.

Examples:
  ./bootstrap.sh --dry-run
  ./bootstrap.sh --zbook --dry-run
  ./bootstrap.sh --zbook
  ./bootstrap.sh --vanilla-arch
  ./bootstrap.sh --no-packages
EOF
}

log() {
  printf '%s\n' "$*"
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

print_cmd() {
  printf '[dry-run]'
  printf ' %q' "$@"
  printf '\n'
}

cleanup() {
  if [[ -n ${YAY_BUILD_DIR:-} && $YAY_BUILD_DIR == /tmp/cachy-dotfiles-yay-bin.* && -d $YAY_BUILD_DIR ]]; then
    rm -rf -- "$YAY_BUILD_DIR"
  fi
}
trap cleanup EXIT

while (($# > 0)); do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --zbook) ZBOOK=1 ;;
    --vanilla-arch) VANILLA_ARCH=1 ;;
    --no-packages) NO_PACKAGES=1 ;;
    --remove-bloat) REMOVE_BLOAT=1 ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      (($# == 0)) || die "unexpected argument: $1 (try --help)"
      break
      ;;
    -*)
      die "unknown option: $1 (try --help)"
      ;;
    *)
      die "unexpected argument: $1 (try --help)"
      ;;
  esac
  shift
done

if ((EUID == 0)); then
  die "do not run bootstrap.sh as root; run it as your normal user (sudo is used only for package steps)"
fi

if ((NO_PACKAGES && REMOVE_BLOAT)); then
  die "--no-packages and --remove-bloat cannot be combined"
fi

if ((VANILLA_ARCH && ZBOOK)); then
  die "--zbook uses CachyOS-only packages (including linux-cachyos-lts) and cannot be combined with --vanilla-arch"
fi

# Load package names from a list file, stripping comments and blank lines.
load_packages() {
  local file_name="$1"
  local -n destination="$2"
  local file="$REPO_DIR/packages/$file_name"
  local raw=""

  destination=()
  [[ -r $file ]] || die "missing package list: packages/$file_name"

  while IFS= read -r raw || [[ -n $raw ]]; do
    raw="${raw%%#*}"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    [[ -z $raw ]] && continue
    if [[ ! $raw =~ ^[a-z0-9@._+-]+$ ]]; then
      die "invalid package entry '$raw' in packages/$file_name"
    fi
    destination+=("$raw")
  done < "$file"
}

verify_zbook_hardware() {
  local product_file="/sys/class/dmi/id/product_name"
  local product=""

  [[ -r $product_file ]] && product="$(<"$product_file")"
  log "Detected hardware product: ${product:-unknown}"
  if [[ $product != "HP ZBook 15 G3" ]]; then
    die "--zbook requires DMI product name 'HP ZBook 15 G3' (detected: ${product:-unknown})"
  fi
}

verify_vanilla_arch_multilib() {
  if ((VANILLA_ARCH == 0 || DRY_RUN || NO_PACKAGES)); then
    return 0
  fi

  command -v pacman >/dev/null 2>&1 || die "pacman not found"
  if ! pacman -Si lib32-vulkan-icd-loader >/dev/null 2>&1; then
    die "lib32-vulkan-icd-loader is not resolvable. Enable [multilib] in /etc/pacman.conf (uncomment the [multilib] section and its Include line), then run 'sudo pacman -Syu' and retry."
  fi
}

install_official_packages() {
  local -a official_pkgs=()
  local -a cachyos_pkgs=()
  local -a zbook_pkgs=()
  local -a sets=()
  local item=""
  local summary=""

  load_packages "official.txt" official_pkgs
  sets+=("official.txt (${#official_pkgs[@]})")

  if ((VANILLA_ARCH)); then
    log "Skipping packages/cachyos.txt because --vanilla-arch was given."
  else
    load_packages "cachyos.txt" cachyos_pkgs
    official_pkgs+=("${cachyos_pkgs[@]}")
    sets+=("cachyos.txt (${#cachyos_pkgs[@]})")
  fi

  if ((ZBOOK)); then
    load_packages "zbook.txt" zbook_pkgs
    official_pkgs+=("${zbook_pkgs[@]}")
    sets+=("zbook.txt (${#zbook_pkgs[@]})")
  fi

  for item in "${sets[@]}"; do
    summary+="${summary:+, }$item"
  done

  log "Official package sets: $summary"
  log "Installing with a full system-upgrade transaction: sudo pacman -Syu --needed"

  if ((DRY_RUN)); then
    print_cmd sudo pacman -Syu --needed -- "${official_pkgs[@]}"
  else
    command -v sudo >/dev/null 2>&1 || die "sudo not found"
    command -v pacman >/dev/null 2>&1 || die "pacman not found"
    sudo pacman -Syu --needed -- "${official_pkgs[@]}"
  fi
}

install_aur_packages() {
  local -a aur_pkgs=()
  local -a yay_targets=()
  local pkg=""
  local tool=""

  load_packages "aur.txt" aur_pkgs
  for pkg in "${aur_pkgs[@]}"; do
    # yay-bin is the helper itself and is handled separately below.
    [[ $pkg == "yay-bin" ]] && continue
    yay_targets+=("$pkg")
  done

  if command -v yay >/dev/null 2>&1; then
    log "yay is already available; skipping the yay-bin bootstrap."
  else
    log "yay is missing; yay-bin will be built from the AUR in a temporary directory under /tmp."
    if ((DRY_RUN)); then
      log "[dry-run] tmpdir=\$(mktemp -d /tmp/cachy-dotfiles-yay-bin.XXXXXX)"
      log "[dry-run] git clone https://aur.archlinux.org/yay-bin.git \"\$tmpdir/yay-bin\""
      log "[dry-run] (cd \"\$tmpdir/yay-bin\" && makepkg -si)"
      log "[dry-run] rm -rf -- \"\$tmpdir\"  # also runs automatically on exit/failure"
    else
      for tool in git makepkg sudo; do
        command -v "$tool" >/dev/null 2>&1 || die "required tool not found: $tool"
      done
      YAY_BUILD_DIR="$(mktemp -d /tmp/cachy-dotfiles-yay-bin.XXXXXX)"
      log "Building yay-bin in $YAY_BUILD_DIR"
      git clone https://aur.archlinux.org/yay-bin.git "$YAY_BUILD_DIR/yay-bin"
      (cd "$YAY_BUILD_DIR/yay-bin" && makepkg -si)
      rm -rf -- "$YAY_BUILD_DIR"
      YAY_BUILD_DIR=""
      command -v yay >/dev/null 2>&1 || die "yay-bin was built, but 'yay' is still not available in PATH"
    fi
  fi

  if ((${#yay_targets[@]} == 0)); then
    log "No non-helper AUR packages to install."
    return
  fi

  log "AUR packages (skipping yay-bin, which is handled separately): ${yay_targets[*]}"
  if ((DRY_RUN)); then
    print_cmd yay -S --needed --aur "${yay_targets[@]}"
  else
    command -v yay >/dev/null 2>&1 || die "yay is not available"
    yay -S --needed --aur "${yay_targets[@]}"
  fi
}

remove_optional_packages() {
  local -a optional_pkgs=()
  local -a installed_pkgs=()
  local pkg=""

  load_packages "optional-remove.txt" optional_pkgs
  for pkg in "${optional_pkgs[@]}"; do
    if pacman -Q "$pkg" >/dev/null 2>&1; then
      installed_pkgs+=("$pkg")
    fi
  done

  if ((${#installed_pkgs[@]} == 0)); then
    log "Optional bloat removal: none of the packages in packages/optional-remove.txt are installed; nothing to remove."
    return
  fi

  log "Optional bloat removal (installed entries only): ${installed_pkgs[*]}"
  if ((DRY_RUN)); then
    print_cmd sudo pacman -Rns -- "${installed_pkgs[@]}"
  else
    command -v sudo >/dev/null 2>&1 || die "sudo not found"
    sudo pacman -Rns -- "${installed_pkgs[@]}"
  fi
}

link_dotfiles() {
  # Explicit per-file mappings: "<source relative to repo>|<target relative to $HOME>".
  # Keep this small and readable; add a line here when a new dotfile is tracked.
  local -a mappings=(
    "dotfiles/.config/fontconfig/fonts.conf|.config/fontconfig/fonts.conf"
  )
  local mapping=""
  local src_rel=""
  local target_rel=""
  local source=""
  local target=""
  local backup=""
  local counter=0

  for mapping in "${mappings[@]}"; do
    src_rel="${mapping%%|*}"
    target_rel="${mapping#*|}"
    source="$REPO_DIR/$src_rel"
    target="$HOME/$target_rel"

    [[ -f $source ]] || die "tracked dotfile is missing: $src_rel"

    if [[ -L $target && "$(readlink -- "$target")" == "$source" ]]; then
      log "ok: $target already links to $src_rel"
      continue
    fi

    if [[ -d $target && ! -L $target ]]; then
      die "target is a directory; refusing to replace it with a symlink: $target"
    fi

    if [[ -e $target || -L $target ]]; then
      backup="${target}.bak"
      counter=1
      while [[ -e $backup || -L $backup ]]; do
        backup="${target}.bak.${counter}"
        counter=$((counter + 1))
      done

      log "Backup: $target -> $backup"
      if ((DRY_RUN)); then
        print_cmd mv -- "$target" "$backup"
      else
        mv -- "$target" "$backup"
      fi
    fi

    if ((DRY_RUN)); then
      print_cmd mkdir -p -- "$(dirname -- "$target")"
      print_cmd ln -s -- "$source" "$target"
    else
      mkdir -p -- "$(dirname -- "$target")"
      ln -s -- "$source" "$target"
      log "Linked: $target -> $source"
    fi
  done
}

refresh_font_cache() {
  if ! command -v fc-cache >/dev/null 2>&1; then
    log "warning: fc-cache not found; skipping font cache refresh."
    return
  fi

  if ((DRY_RUN)); then
    print_cmd fc-cache -f
  else
    log "Refreshing font cache: fc-cache -f"
    fc-cache -f
  fi
}

apply_gnome_settings() {
  local script="$REPO_DIR/scripts/gnome-settings.sh"

  [[ -f $script ]] || die "missing script: scripts/gnome-settings.sh"
  if ((DRY_RUN)); then
    log "GNOME settings:"
    "$script" --dry-run
  else
    log "Applying GNOME settings:"
    "$script"
  fi
}

run_zbook_checks() {
  local script="$REPO_DIR/scripts/zbook-check.sh"

  [[ -f $script ]] || die "missing script: scripts/zbook-check.sh"
  if ((DRY_RUN)); then
    log "ZBook checks:"
    print_cmd "$script"
  else
    log "Running ZBook checks (read-only):"
    "$script"
  fi
}

if ((ZBOOK)); then
  verify_zbook_hardware
fi

verify_vanilla_arch_multilib

if ((NO_PACKAGES)); then
  log "Skipping all package operations because --no-packages was given."
else
  install_official_packages
  install_aur_packages
  if ((REMOVE_BLOAT)); then
    remove_optional_packages
  fi
fi

link_dotfiles
refresh_font_cache
apply_gnome_settings

if ((ZBOOK)); then
  if ((NO_PACKAGES)); then
    log "Skipping ZBook package checks because --no-packages was given."
  else
    run_zbook_checks
  fi
fi

if ((DRY_RUN)); then
  log "Dry run complete: no files, packages, or settings were changed."
else
  log "Bootstrap complete."
  log "  - Log out and back in (or restart GNOME Shell) if the GNOME settings do not apply immediately."
  if ((ZBOOK && ! NO_PACKAGES)); then
    log "  - Reboot to boot the installed kernel/NVIDIA driver, then verify with: ./scripts/zbook-check.sh"
  fi
fi
