# CPM (Crest-IDE Package Manager)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)
[![Language: POSIX shell](https://img.shields.io/badge/language-POSIX%20sh-blue.svg)](#)
[![Ecosystem: Crest-IDE](https://img.shields.io/badge/ecosystem-Crest--IDE-purple.svg)](https://github.com/Crest-IDE/CPM)

**CPM** is the package manager for Void Linux & Crest-IDE environments. It
provides an APT-style frontend over Void's native `xbps` tools alongside a
local extension manager for the Crest-IDE Android editor.

This repository contains the **POSIX shell implementation** (`#!/bin/sh`,
no build step, no Rust/Cargo at runtime). The historical Rust
implementation is preserved in [`src/`](src/) and at git tag
`rust-baseline` as a rollback/reference baseline; it is not built or used
by the shell version. See [MIGRATION.md](MIGRATION.md) for the full
migration report and [INTEGRATION.md](INTEGRATION.md) for the changes
required in Crest-Packages / Crest-Tools / Crest-CLI.

---

## ⚡ Features

- **APT-style syntax**: `cpm install`, `cpm remove`, `cpm update`,
  `cpm upgrade` wrapping Void's `xbps`.
- **Simulation mode**: dry-runs (`--simulate` / `-s`) before modifying
  system packages, with a download/disk-size preview.
- **Three backends**, auto-detected in this order:
  1. native `xbps-install` in `PATH` (inside Void Linux),
  2. `~/login-void.sh` (Termux → Void rootfs wrapper),
  3. `proot-distro login void`.
- **Crest-IDE extension manager**: list / create / remove extensions in
  `~/.crestcode/extensions/` (works without any XBPS backend).
- **Persistent config** in `~/.config/cpm/config` (`key=value`, see below).

Dependencies are only POSIX utilities (`awk`, `sed`, `tr`, `cat`,
`mkdir`, `rm`, `cp`, `mv`, `dirname`, `readlink`). `jq` is optional and
used opportunistically when reading extension manifests. The
`ext package` / `ext publish` subcommands additionally require `python3`.

## 📦 Installation

No compilation is needed. Put `bin/cpm` on your `PATH` together with the
`lib/` and `commands/` directories (keep them next to each other):

```bash
cp -r bin lib commands /path/on/your/PATH/cpm-tree/   # e.g. /usr/local/lib/cpm
ln -s /usr/local/lib/cpm/bin/cpm /usr/local/bin/cpm
```

or simply clone the repo and symlink:

```bash
git clone https://github.com/Crest-IDE/CPM.git
ln -s "$PWD/CPM/bin/cpm" ~/.local/bin/cpm
```

`cpm` resolves its library directory relative to the script location
(following symlinks), so a symlinked `cpm` on `PATH` works.

## 📖 Usage

### Package management (`xbps` wrapper)

| Command | Equivalent `xbps` | Description |
| :--- | :--- | :--- |
| `cpm install <pkg...>` | `xbps-install <pkg...>` | Installs one or more packages |
| `cpm remove <pkg...>` | `xbps-remove <pkg...>` | Removes specified packages |
| `cpm update` | `xbps-install -S` | Updates package repository indexes |
| `cpm upgrade` | `xbps-install -u` | Upgrades installed packages |
| `cpm search <query>` | `xbps-query -Rs <query>` | Searches available packages |
| `cpm list` | `xbps-query -l` | Lists all installed packages |

Options for `install` / `remove` / `upgrade`:
`-s`/`--simulate` preview only, `-y`/`--yes` skip confirmation.
`--no-banner` (global) suppresses the banner on any command, `-h`/`--help`
and `-V`/`--version` work as usual.

```bash
cpm install git curl -s     # simulate
cpm --no-banner install git
```

Failures exit non-zero (the `xbps` exit status is propagated; usage
errors exit `2`), so `cpm` is safe to use in scripts.

### Configuration (`cpm config`)

Settings live in `~/.config/cpm/config` as simple `key=value` lines
(override with `$CPM_CONFIG`). A legacy TOML file
(`~/.config/cpm/config.toml`, or `$CPM_CONFIG` pointing at a TOML file)
is migrated automatically on first use: the original is backed up to
`<file>.bak` first and is never modified until the converted file has
been written successfully.

| Command | Description |
| :--- | :--- |
| `cpm config list` | Show all settings, defaults and the config path |
| `cpm config get [key]` | Print one value (no key = full list) |
| `cpm config set <key> <value>` | Set a boolean (`true/false`, `yes/no`, `1/0`) |
| `cpm config path` | Print the active config file path |
| `cpm config reset` | Restore defaults |

Keys: `show_banner` (true), `auto_yes` (false), `color` (true),
`show_hints` (true); aliases `banner`, `yes`, `colors`, `hints` are
accepted. Writes are atomic (temp file + rename).

### Extensions (`cpm ext`)

| Command | Description |
| :--- | :--- |
| `cpm ext list` | List extensions in `~/.crestcode/extensions/` |
| `cpm ext new <id> [-n <name>]` | Scaffold `<id>/extension.json` + `index.js` (+ `.crest-registry.json` metadata template) |
| `cpm ext remove <id>` | Remove an extension directory |
| `cpm ext package [DIR] [-o <file.cpm>]` | Validate the manifest and build a deterministic `.cpm` (nested `extension/` layout) |
| `cpm ext publish [DIR] [options]` | Build the registry submission payload; `--dry-run` (default) prints it, `--submit` creates the `[publish]` issue via `gh`, `--watch` also waits for the validation bot comment |

```bash
cpm ext new acme.my-theme -n "My Theme"
# edit extension.json (capabilities, contributes, ...) and .crest-registry.json
cpm ext package acme.my-theme            # -> acme.my-theme-0.1.0.cpm (+ sha256/size)
cpm ext publish acme.my-theme --license MIT \
    --repo-url https://github.com/acme/my-theme --submit --watch
```

`ext package`/`ext publish` additionally require `python3` (JSON handling +
deterministic ZIP writing); `--submit` requires an authenticated `gh` CLI.
Publishing is still maintainer-gated: submitting the issue only starts
validation — a maintainer dispatches the registry PR and merges it
(see Extensions-Registry CONTRIBUTING.md).

Extension ids containing `/` (or `.`/`..`) are rejected.

## 🧪 Testing

The regression suite uses fake `xbps-*` executables and needs no Void
system. Run it under any POSIX shell (dash recommended):

```bash
sh tests/run-tests.sh dash
sh tests/run-tests.sh bash
```

It covers backend detection (native / login-void / proot), dry-run
parsing, confirmation, simulation, failure exit codes, config migration,
extension lifecycle, missing dependencies, and paths/arguments with
spaces. 38 tests.

## 📂 Project structure

```text
bin/cpm                  entry point (parsing, banner, dispatch)
lib/core.sh              temp workspace, string utilities
lib/ui.sh                banner, colored messages, tables, sizes
lib/config.sh            key=value config + TOML migration
lib/backend.sh           XBPS detection/execution + output parsing
lib/package.sh           install/remove/update/upgrade/search/list logic
lib/extension.sh         extension list/new/remove + manifest parsing
commands/*.sh            per-command argument parsing (install, ...)
tests/run-tests.sh       regression suite
tests/fake/              fake xbps-*/proot-distro/login-void.sh
src/                     historical Rust implementation (rust-baseline)
```

## 📜 License

Apache-2.0 — see [LICENSE](LICENSE) (Copyright 2026 Crest-IDE Team).
