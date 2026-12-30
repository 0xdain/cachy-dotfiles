#!/usr/bin/env bash
# Apply the small, explicit set of GNOME settings managed by this repository.
# Only these five keys are changed; no dconf dump is imported.

set -Eeuo pipefail

DRY_RUN=0

usage() {
  cat <<'EOF'
Usage: scripts/gnome-settings.sh [--dry-run]

Apply only these GSettings keys:
  org.gnome.desktop.interface font-name            = IBM Plex Sans 11
  org.gnome.desktop.interface document-font-name   = IBM Plex Sans 12
  org.gnome.desktop.interface monospace-font-name  = IBM Plex Mono 11
  org.gnome.shell             always-show-log-out  = true
  org.gnome.desktop.input-sources sources          = [('xkb', 'us'), ('xkb', 'eg')]

Run as your normal user inside a GNOME session. --dry-run prints old/planned
values without changing anything.
EOF
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

log() {
  printf '%s\n' "$*"
}

while (($# > 0)); do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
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

if ((EUID == 0)); then
  die "do not run gnome-settings.sh as root; run it as your normal user inside your GNOME session"
fi

command -v gsettings >/dev/null 2>&1 || die "gsettings not found; GNOME must be installed"

schemas="$(gsettings list-schemas 2>/dev/null)" || die "cannot list GSettings schemas"
if ! gsettings get org.gnome.desktop.interface font-name >/dev/null 2>&1; then
  die "cannot read GSettings; run this inside your GNOME desktop session as your normal user"
fi

# Format: schema|key|value passed to 'gsettings set'|expected output of 'gsettings get'
entries=(
  "org.gnome.desktop.interface|font-name|IBM Plex Sans 11|'IBM Plex Sans 11'"
  "org.gnome.desktop.interface|document-font-name|IBM Plex Sans 12|'IBM Plex Sans 12'"
  "org.gnome.desktop.interface|monospace-font-name|IBM Plex Mono 11|'IBM Plex Mono 11'"
  "org.gnome.shell|always-show-log-out|true|true"
  "org.gnome.desktop.input-sources|sources|[('xkb', 'us'), ('xkb', 'eg')]|[('xkb', 'us'), ('xkb', 'eg')]"
)

for entry in "${entries[@]}"; do
  IFS='|' read -r schema key value expected <<<"$entry"

  if ! grep -Fxq -- "$schema" <<<"$schemas"; then
    die "required GSettings schema is missing: $schema"
  fi

  if [[ "$(gsettings writable "$schema" "$key" 2>/dev/null || true)" != "true" ]]; then
    die "GSettings key is not writable: $schema $key"
  fi

  current="$(gsettings get "$schema" "$key")"
  if [[ $current == "$expected" ]]; then
    log "ok: $schema $key is already $current"
    continue
  fi

  if ((DRY_RUN)); then
    printf '[dry-run] gsettings set %q %q %q  # current: %s -> %s\n' "$schema" "$key" "$value" "$current" "$expected"
    continue
  fi

  gsettings set "$schema" "$key" "$value"
  actual="$(gsettings get "$schema" "$key")"
  if [[ $actual != "$expected" ]]; then
    die "verification failed for $schema $key: expected $expected, got $actual"
  fi
  log "set: $schema $key = $actual"
done

if ((DRY_RUN)); then
  log "Dry run complete: no GSettings values were changed."
else
  log "GNOME settings applied."
fi
