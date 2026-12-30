# cachy-dotfiles

[![Lint](https://github.com/0xdain/cachy-dotfiles/actions/workflows/lint.yml/badge.svg)](https://github.com/0xdain/cachy-dotfiles/actions/workflows/lint.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A small, safe bootstrap and dotfiles repo for recreating a clean CachyOS GNOME + fish setup.
Portable enough for vanilla Arch, with explicit package lists, symlink backups, and optional hardware profiles.

## Features

- CachyOS and vanilla Arch package profiles: portable, CachyOS-only, optional ZBook, AUR, and opt-in removal lists.
- GNOME and shell setup: stock CachyOS fish config, IBM Plex Sans/Mono fonts, and IBM Plex Sans Arabic fallback.
- Five focused GNOME settings applied via `gsettings` (fonts, log-out button, and keyboard input sources); no dconf dump.
- Safe by default: `--dry-run`, per-file symlinks, rotating `.bak` backups, and no automatic package removal.
- Optional HP ZBook 15 G3 profile (`--zbook`) and vanilla Arch mode (`--vanilla-arch`) with a `[multilib]` preflight.
- Refreshable package lists and GitHub Actions linting.

## Quick Start

Run as your normal user; `sudo` is only used for package operations. Preview first:

```bash
git clone https://github.com/0xdain/cachy-dotfiles.git
cd cachy-dotfiles
./bootstrap.sh --dry-run
./bootstrap.sh
```

On the example HP ZBook 15 G3:

```bash
./bootstrap.sh --zbook --dry-run
./bootstrap.sh --zbook
```

On vanilla Arch (enable `[multilib]` in `/etc/pacman.conf` first):

```bash
./bootstrap.sh --vanilla-arch --dry-run
./bootstrap.sh --vanilla-arch
```

## Flags

| Flag | Purpose |
|---|---|
| `--dry-run` | Preview every action; no writes, backups, package changes, or `sudo`. |
| `--zbook` | Install `packages/zbook.txt` (DMI-checked example HP ZBook 15 G3 profile) and verify DKMS. |
| `--vanilla-arch` | Skip `packages/cachyos.txt`; verify `lib32-vulkan-icd-loader` resolves via `pacman -Si`. |
| `--no-packages` | Skip all package installs/removals; only link dotfiles and apply GNOME settings. |
| `--remove-bloat` | Opt in to removing installed entries from `packages/optional-remove.txt` with `pacman -Rns`. |
| `-h`, `--help` | Show usage. |

## What's Included

- `bootstrap.sh` — package installation, AUR helper bootstrap, dotfile symlinks, font cache refresh, and GNOME settings.
- `dotfiles/.config/fontconfig/fonts.conf` — IBM Plex Sans Arabic fallback for Arabic `sans-serif`.
- `scripts/gnome-settings.sh` — applies only five keys: font names, `always-show-log-out`, and `xkb` input sources.
- `scripts/refresh-lists.sh` — safe `--dry-run` preview or `--apply` refresh of the package lists from `pacman`.
- `scripts/zbook-check.sh` — read-only DMI, package, and `dkms status` verification for the example ZBook profile.
- `packages/official.txt`, `cachyos.txt`, `zbook.txt`, `aur.txt`, `optional-remove.txt` — explicit package lists.
- `.github/workflows/lint.yml` — `bash -n`, ShellCheck, and `--help` smoke tests on push/PR.

Fish (`~/.config/fish/config.fish`) is not tracked because the stock CachyOS config is already provided by `cachyos-fish-config`.
The bootstrap does not import dconf dumps, browser data, SSH keys, or credentials.

## Forking / Customizing for Your Machine

- `--zbook` / `packages/zbook.txt` is an **example hardware profile** for the HP ZBook 15 G3 (NVIDIA 580xx legacy DKMS, Intel graphics/audio, LTS kernel), not a requirement. Adapt `zbook.txt` for your hardware, or update the DMI check in `bootstrap.sh` and `scripts/zbook-check.sh`.
- Edit `scripts/gnome-settings.sh` to change the GNOME keys or input sources; the example uses US English and Arabic (`[('xkb', 'us'), ('xkb', 'eg')]`).
- Run `./scripts/refresh-lists.sh --dry-run` to preview list changes on your machine, then `./scripts/refresh-lists.sh --apply`. Review warnings for unrecognized hardware/CachyOS-specific packages.
- Add a dotfile by placing it under `dotfiles/` and adding a mapping in `link_dotfiles()` in `bootstrap.sh`.
- Before committing changes, run `bash -n bootstrap.sh scripts/*.sh`, `shellcheck bootstrap.sh scripts/*.sh`, and the `--dry-run` checks.

## License

MIT License, 2026 Abdallah Ibrahim / 0xdain. See [`LICENSE`](LICENSE).
