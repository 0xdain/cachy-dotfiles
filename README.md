# cachy-dotfiles

A small, safe, reusable dotfiles and bootstrap repo for recreating a clean
CachyOS GNOME + fish setup on a fresh CachyOS install, or a portable subset on
vanilla Arch. It is designed to be readable for a beginner: plain Bash, explicit
package lists, explicit symlinks, `.bak` backups, and no hidden magic.

- **Target machine used for the snapshot:** HP ZBook 15 G3 running CachyOS (GNOME + fish)
- **Snapshot date:** 2026-12-30
- **Default approach:** simple Bash script with explicit per-file symlinks (no GNU Stow dependency)

## Quick start

Run everything as your normal user. `bootstrap.sh` calls `sudo` only for the
specific `pacman` / `makepkg` steps. Never run the whole script with `sudo`.

```bash
cd ~/projects/cachy-dotfiles

# 1. Preview first - no files, packages, backups, or GSettings are changed.
./bootstrap.sh --dry-run

# 2. On this HP ZBook 15 G3: preview, then apply.
./bootstrap.sh --zbook --dry-run
./bootstrap.sh --zbook

# On a CachyOS AMD desktop later (no ZBook profile):
./bootstrap.sh --dry-run
./bootstrap.sh

# On vanilla Arch (skip CachyOS-only packages):
./bootstrap.sh --vanilla-arch --dry-run
./bootstrap.sh --vanilla-arch
```

Other useful invocations:

```bash
./bootstrap.sh --no-packages        # only symlink dotfiles + apply GNOME settings
./bootstrap.sh --remove-bloat       # opt-in: remove installed optional-remove.txt entries
./bootstrap.sh --remove-bloat --dry-run
./scripts/gnome-settings.sh --dry-run
./scripts/zbook-check.sh            # read-only ZBook verification, safe to re-run
./scripts/refresh-lists.sh --dry-run # preview package-list refresh (safe default)
./bootstrap.sh --help
```

## Before committing (quick reminder)

Run the syntax check and dry-run checks before every commit, and review what is staged:

```bash
bash -n bootstrap.sh scripts/*.sh
./bootstrap.sh --dry-run
./bootstrap.sh --zbook --dry-run     # on the ZBook
./bootstrap.sh --vanilla-arch --dry-run
./scripts/refresh-lists.sh --dry-run
git status --short
git diff --cached
```

Confirm that only intended files are staged: no `.bak` files, secrets, tokens,
OpenCode data, browser profiles, SSH files, caches, or other private data.

## Repository layout

```text
cachy-dotfiles/
├── .github/
│   └── workflows/
│       └── lint.yml                    # CI: bash -n, ShellCheck, --help smoke tests
├── .gitignore
├── LICENSE                             # MIT License (2026 Abdallah Ibrahim / 0xdain)
├── README.md
├── bootstrap.sh
├── dotfiles/
│   └── .config/
│       └── fontconfig/
│           └── fonts.conf              # IBM Plex Sans Arabic fallback rule
├── packages/
│   ├── official.txt                    # 159 portable Arch official packages
│   ├── cachyos.txt                     # 23 CachyOS-specific official packages
│   ├── zbook.txt                       # 16 HP ZBook 15 G3 official packages
│   ├── aur.txt                         # 2 AUR packages
│   └── optional-remove.txt             # 10 opt-in bloat-removal candidates
└── scripts/
    ├── gnome-settings.sh               # applies only the 5 tracked GSettings keys
    ├── refresh-lists.sh                # preview/apply package-list refresh
    └── zbook-check.sh                  # read-only DMI, package, and DKMS checks
```

## Options

| Flag | What it does |
|---|---|
| *(none)* | Installs `official.txt` + `cachyos.txt` + AUR packages using `sudo pacman -Syu --needed`, links dotfiles with backups, refreshes the font cache, and applies GNOME settings. |
| `--dry-run` | Prints planned commands and backup paths. Makes no files/directories, no symlinks, no backups, no `fc-cache` writes, no GSettings changes, no package changes, and never invokes `sudo`. |
| `--zbook` | Requires DMI product name `HP ZBook 15 G3` before changing anything. Adds `zbook.txt` to the official package transaction and runs `scripts/zbook-check.sh`. Cannot be combined with `--vanilla-arch`. |
| `--vanilla-arch` | Skips `cachyos.txt`; only portable `official.txt`, AUR packages, dotfiles, and GNOME settings are installed. Before package changes (unless `--dry-run`/`--no-packages`), checks that `lib32-vulkan-icd-loader` resolves via `pacman -Si` and fails early with `[multilib]` instructions if not. |
| `--no-packages` | Skips all package installation and removal. Only links dotfiles, refreshes fonts, and applies GNOME settings. Cannot be combined with `--remove-bloat`. |
| `--remove-bloat` | Explicit opt-in to remove **currently installed** packages listed in `optional-remove.txt`, using `sudo pacman -Rns` with normal interactive confirmation. Off by default. |
| `-h`, `--help` | Show usage. |

`--zbook --no-packages` still checks the DMI (because `--zbook` was requested),
then skips packages and ZBook package checks, doing only dotfiles + GNOME.

## What the bootstrap does

1. **Safety checks**
   - Refuses to run as root.
   - Rejects incompatible flag combinations.
   - With `--zbook`, verifies `/sys/class/dmi/id/product_name` is
     `HP ZBook 15 G3` before any change.
   - With `--vanilla-arch` (and not `--dry-run`/`--no-packages`), checks that
     `lib32-vulkan-icd-loader` is resolvable via `pacman -Si`; otherwise it fails
     early and tells you to enable `[multilib]` in `/etc/pacman.conf`.
2. **Official packages** (unless `--no-packages`)
   - Loads `official.txt`, plus `cachyos.txt` unless `--vanilla-arch`, plus
     `zbook.txt` if `--zbook`.
   - Installs every enabled set in one full system-upgrade transaction:
     `sudo pacman -Syu --needed -- <packages>`.
   - Uses `-Syu`, not bare `-S`, to avoid stale-mirror 404s and partial upgrades
     on fresh ISOs. Never uses `--noconfirm` or `--force`.
3. **AUR packages** (unless `--no-packages`)
   - If `yay` is missing, creates a temporary directory under `/tmp` with
     `mktemp -d /tmp/cachy-dotfiles-yay-bin.XXXXXX`, clones
     `https://aur.archlinux.org/yay-bin.git`, runs `makepkg -si`, and removes
     the temporary directory afterward (also on failure via an `EXIT` trap).
   - Runs `yay -S --needed --aur` only for non-helper AUR entries;
     `yay-bin` is skipped there because it is the helper itself.
   - If `yay` is already available, the bootstrap step is skipped.
4. **Optional bloat removal** (only with `--remove-bloat`)
   - Checks which entries from `optional-remove.txt` are actually installed and
     removes only those with `sudo pacman -Rns`. No `--noconfirm`.
5. **Dotfiles and backups**
   - Explicit per-file symlinks, not whole-directory replacement.
   - Existing target is renamed to `<target>.bak`; if that exists, the next free
     name is `<target>.bak.1`, `.bak.2`, etc. Older backups are never overwritten.
   - Already-correct symlinks are left alone. A directory at a file target
     aborts safely instead of being replaced.
   - `--dry-run` prints the exact backup and symlink operations without running them.
6. **Fonts and GNOME**
   - Runs `fc-cache -f` after linking `fonts.conf`.
   - Runs `scripts/gnome-settings.sh`, which changes only the five explicit keys
     listed below.
7. **ZBook checks**
   - With `--zbook` and package steps enabled, runs `scripts/zbook-check.sh`.

## Package lists

| File | Entries | When installed | Contents / notes |
|---|---:|---|---|
| `packages/official.txt` | 159 | Always (unless `--no-packages`) | Portable official-repo packages from `pacman -Qqen`, verified as available in Arch `core`/`extra`/`multilib`. |
| `packages/cachyos.txt` | 23 | Default on CachyOS; skipped with `--vanilla-arch` | CachyOS-only packages: `cachy-update`, all explicit `cachyos-*`, `chwd`, `grub-hook`, `linux-cachyos`, `linux-cachyos-headers`. |
| `packages/zbook.txt` | 16 | Only with `--zbook` | HP ZBook 15 G3 profile: NVIDIA 580xx DKMS stack, Intel microcode/graphics/audio, and `linux-cachyos-lts` + headers. |
| `packages/aur.txt` | 2 | Always (unless `--no-packages`) | `yay-bin` (helper bootstrap) and `google-chrome` (`yay -S --needed --aur`). |
| `packages/optional-remove.txt` | 10 | Only with `--remove-bloat` | Opt-in bloat-removal candidates, not part of the explicit package snapshot. |

**Accounting:** `official.txt` (159) + `cachyos.txt` (23) + `zbook.txt` (16) =
198, which is the full `pacman -Qqen` snapshot. Adding `aur.txt` (2) gives the
full 200-package explicit snapshot.

### CachyOS-specific packages

- `cachyos.txt` is installed by default on CachyOS and skipped with
  `--vanilla-arch`.
- `linux-cachyos-lts` and `linux-cachyos-lts-headers` intentionally live in
  `zbook.txt`, not `cachyos.txt`, so the LTS fallback kernel is installed only
  with `--zbook`.
- `ananicy-cpp`, `cachyos-ananicy-rules`, and `scx-*` are currently installed as
  dependencies of `cachyos-settings` / `cachyos-kernel-manager`, not as explicit
  packages. They are therefore not listed as explicit entries; they are pulled in
  automatically by the CachyOS packages. `scx-*` likewise comes via dependencies.

### AUR helper and temporary build directory

`yay-bin` cannot install itself, so if `yay` is missing:

```text
tmpdir=$(mktemp -d /tmp/cachy-dotfiles-yay-bin.XXXXXX)
git clone https://aur.archlinux.org/yay-bin.git "$tmpdir/yay-bin"
(cd "$tmpdir/yay-bin" && makepkg -si)
rm -rf -- "$tmpdir"
```

The cleanup also runs on failure or interruption. `yay-bin` is then excluded
from the `yay -S --needed --aur` target list. On a fresh machine this requires a
working `sudo` setup and network access before starting; `git`, `base-devel`
(`makepkg`), and `sudo` are part of `official.txt` and are installed before this
AUR step runs.

### Refreshing the lists later

Run this on the machine being exported (no `sudo` needed):

```bash
./scripts/refresh-lists.sh --dry-run   # default; preview diffs only
./scripts/refresh-lists.sh --apply     # write the four package lists
```

The script reads `pacman -Qqen` (explicit official) and `pacman -Qqem` (explicit
AUR), sorts entries, and regenerates the four files with clean header comments,
current counts, and date. Existing `cachyos.txt`/`zbook.txt` entries are treated
as known classifications, and `cachy-*`, `cachyos-*`, `linux-cachyos*`, `chwd`,
`grub-hook`, `scx-*`, `ananicy-cpp`, and `linux-cachyos-lts*` patterns are
classified automatically. Newly added packages that look CachyOS- or
hardware-specific but are not recognized are clearly warned about before being
placed in `official.txt`; move them to `cachyos.txt` or `zbook.txt` if needed
and re-run. `optional-remove.txt` is never modified. The raw exports remain:

```bash
pacman -Qqen   # explicit official packages
pacman -Qqem   # explicit AUR packages
```

## CachyOS vs vanilla Arch and future AMD desktop

- **Default mode targets CachyOS** (CachyOS repositories enabled). The CachyOS
  kernel, packages, and mirrorlist tools come from `cachyos.txt`.
- **`--vanilla-arch`** skips `cachyos.txt`. `official.txt` contains only packages
  available from Arch `core`/`extra`/`multilib`; enable `[multilib]` first for
  `lib32-vulkan-icd-loader` (the bootstrap preflight checks this via
  `pacman -Si` and fails early with instructions if missing). AUR packages still
  install via `yay`. `--zbook` is rejected with `--vanilla-arch` because the
  ZBook profile and LTS kernel are CachyOS-specific.
- **Future AMD desktop on CachyOS:** run `./bootstrap.sh` without `--zbook`. No
  NVIDIA packages and no `linux-cachyos-lts` are installed. Add `amd-ucode` and
  the appropriate AMD GPU packages for that machine; the Intel microcode/GPU
  entries are in `zbook.txt` and stay out of the base list.
- **Vanilla Arch:** `official.txt` deliberately excludes CachyOS packages and
  `grub-hook`. Any Arch-specific kernel/GPU/firmware choices belong in your own
  post-bootstrap package additions; this repo does not modify mirrorlists or
  boot configuration.

## Dotfiles and GNOME settings

### Fontconfig

`dotfiles/.config/fontconfig/fonts.conf` is the current clean 9-line config. It
prepends `IBM Plex Sans Arabic` for Arabic `sans-serif` text. The font comes from
`ttf-ibm-plex`, which is in `official.txt`.

### GNOME keys applied

`scripts/gnome-settings.sh` applies only these five keys:

| Schema | Key | Value |
|---|---|---|
| `org.gnome.desktop.interface` | `font-name` | `IBM Plex Sans 11` |
| `org.gnome.desktop.interface` | `document-font-name` | `IBM Plex Sans 12` |
| `org.gnome.desktop.interface` | `monospace-font-name` | `IBM Plex Mono 11` |
| `org.gnome.shell` | `always-show-log-out` | `true` |
| `org.gnome.desktop.input-sources` | `sources` | `[('xkb', 'us'), ('xkb', 'eg')]` |

- No dconf dump is stored or imported. Every other key (clock format, color
  scheme, GTK theme, button layout, etc.) is left untouched.
- The script runs as your normal user inside a GNOME session, checks that the
  schemas/keys are available and writable, shows current values, skips values
  that already match, and verifies each change. `--dry-run` prints old -> new
  without writing.
- Log out and back in if a change does not appear immediately.

### Fish config is intentionally not tracked

`~/.config/fish/config.fish` on the source machine is identical to the default
`/etc/skel/.config/fish/config.fish` installed by `cachyos-fish-config` (it only
sources the CachyOS config and has a commented greeting). There are no custom
aliases, functions, or environment changes to save. `fish_variables` and history
are ignored. If you add custom fish settings later, place the file at
`dotfiles/.config/fish/config.fish` and add a mapping line in `link_dotfiles()`
in `bootstrap.sh`.

## ZBook 15 G3 hardware profile

`packages/zbook.txt` contains 16 official-repo packages:

- NVIDIA 580xx legacy stack: `nvidia-580xx-dkms`, `nvidia-580xx-utils`,
  `nvidia-580xx-settings`, `opencl-nvidia-580xx`, `nvidia-prime`,
  `libva-nvidia-driver`, `lib32-nvidia-580xx-utils`, `lib32-opencl-nvidia-580xx`
- Intel CPU/graphics/audio: `intel-ucode`, `intel-media-driver`,
  `intel-media-sdk`, `vulkan-intel`, `lib32-vulkan-intel`, `sof-firmware`
- Fallback kernel: `linux-cachyos-lts`, `linux-cachyos-lts-headers`

`scripts/zbook-check.sh` is read-only:

- Checks DMI product is `HP ZBook 15 G3`.
- Checks all packages in `zbook.txt` are installed, and explicitly reports
  `nvidia-580xx-dkms`, `linux-cachyos-lts`, and `linux-cachyos-lts-headers`.
- Prints full `dkms status` and checks that an `nvidia/...: installed` entry
  exists for each installed `linux-cachyos` and `linux-cachyos-lts` kernel.

The check runs during `./bootstrap.sh --zbook`. If it reports a kernel/DKMS
issue right after installation, reboot and run it again:

```bash
./scripts/zbook-check.sh
nvidia-smi   # optional post-reboot sanity check
```

## Optional bloat removal

`packages/optional-remove.txt` lists 10 curated candidates:
`alacritty`, `ptyxis`, `micro`, `cachyos-micro-settings`, `glances`, `meld`,
`noto-fonts-cjk`, `simple-scan`, `decibels`, `malcontent`.

Status re-checked on 2026-12-30:

- `simple-scan`: **not installed**
- `decibels`: **not installed**
- `malcontent`: **not installed** (`libmalcontent` is an installed dependency
  library, not the `malcontent` application package, and is not in the list)
- All other entries: **not installed**

So `./bootstrap.sh --remove-bloat` currently makes no changes. If any of these
are installed later, `--remove-bloat --dry-run` shows exactly which installed
entries would be passed to `sudo pacman -Rns`; the real run still requires
normal pacman confirmation. Nothing is removed without the explicit flag.

## Backups, recovery, and safety notes

- The only dotfile symlink target is `~/.config/fontconfig/fonts.conf`.
- Existing files/symlinks are renamed, not copied, to `.bak` (or `.bak.N`).
- To restore manually after an applied bootstrap:

  ```bash
  rm ~/.config/fontconfig/fonts.conf
  mv ~/.config/fontconfig/fonts.conf.bak ~/.config/fontconfig/fonts.conf
  ```

- Symlinks point to this repo by absolute path. If you move the repo, re-run
  `./bootstrap.sh --no-packages` (it backs up the old symlinks first).
- GSettings changes are not backed up; only the five keys above are modified,
  and `gnome-settings.sh` prints their old values before changing them.
- Package transactions use pacman's normal prompts. The script does not force
  conflict resolution, remove conflicting drivers, edit repositories, or modify
  bootloaders. Resolve packages conflicts manually if pacman reports them.
- `--dry-run` never invokes `sudo`; it only prints the `sudo ...` commands it
  would run and reads existing state for previews.

## Secret hygiene

Tracked files are only this README, `.gitignore`, the scripts, the package lists,
and `fonts.conf`. Nothing is copied from OpenCode, browsers, SSH, keyrings, or
caches. `.gitignore` blocks, among other things:

- backups (`*.bak`, `*.bak.*`)
- environment files, credentials, API keys, tokens, private keys
- OpenCode config/data/auth/database paths
- browser profiles, cookies, login data, SQLite databases
- SSH, GPG, keyrings, cloud/CLI credential directories
- shell state/history, font/app caches, build artifacts, logs

`.gitignore` is only a safety net: always review `git diff --cached` before
committing, and never copy credential or application-data files into this repo.

## CI lint workflow

`.github/workflows/lint.yml` runs on every push and pull request on
`ubuntu-latest`: `bash -n bootstrap.sh scripts/*.sh`, ShellCheck over the same
scripts, and `--help` smoke tests for `bootstrap.sh`, `gnome-settings.sh`,
`zbook-check.sh`, and `refresh-lists.sh`. The workflow needs no `pacman` or
Arch-specific packages.

## License

MIT License, 2026 Abdallah Ibrahim / 0xdain. See [`LICENSE`](LICENSE).
