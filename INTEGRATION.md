# Crest Integration Impact Report

Exact changes needed outside this repository after the shell rewrite is
committed. **None of these were applied** (no external repo was touched
during migration/rewrite). Each item needs its own authorization/commit.

## 1. Crest-Packages (`srcpkgs/cpm/`)

Current template (audited):

```text
pkgname=cpm
version=0.1.1
revision=2
archs="aarch64"
short_desc="CrestEditor Package Manager - Modern XBPS frontend & Extension Manager"
maintainer="CrestEditor Team <contact@crestcode.dev>"
license="MIT"
homepage="https://github.com/crestcode/cpm"
do_install() { vbin ${FILESDIR}/cpm }
```

Required changes:

1. `license="MIT"` → `license="Apache-2.0"` (source has always been
   Apache-2.0; the template was wrong).
2. `homepage` → `https://github.com/Crest-IDE/CPM` (old `crestcode/cpm`
   is 404).
3. `short_desc` branding: `CrestEditor` → `Crest-IDE` (cosmetic).
4. Replace the single prebuilt binary in `files/cpm` with the script
   tree. `do_install()` must install `bin/cpm` plus `lib/` and
   `commands/` preserving their relative layout, e.g.:

   ```sh
   do_install() {
       vbin ${FILESDIR}/bin/cpm
       vmkdir usr/lib/cpm
       vcopy ${FILESDIR}/lib usr/lib/cpm
       vcopy ${FILESDIR}/commands usr/lib/cpm
       # bin/cpm resolves ../lib from its own location -> /usr/lib/cpm layout
       # requires the installed path to be /usr/lib/cpm/bin/cpm, so instead:
   }
   ```

   Recommended installed layout (matches the repo tree, zero code
   changes): install the whole tree to `/usr/lib/cpm/` and symlink
   `/usr/bin/cpm` → `../lib/cpm/bin/cpm` (symlink following is
   implemented; `vbin` alone would break lib resolution because
   `../lib` relative to `/usr/bin` does not exist).
5. `version=` must track `VERSION="0.1.1"` in `bin/cpm` (was extracted
   from `Cargo.toml` by the sync workflow).
6. Dependencies: add `depends="awk sed"` (currently none; the Rust
   binary was static). `jq` stays optional (fallback parser exists);
   do **not** add it as a hard dependency for cpm.

Chsh template (`srcpkgs/chsh`) is unaffected except the same branding
note applies (`license="MIT"` vs its Apache header — separate fix).

## 2. Crest-Tools (source monorepo)

Files referencing the old Rust build:

- `.github/workflows/sync-crest-packages.yml`
  - Remove the Rust/aarch64-musl build steps and the `packages/cpm/**`
    trigger, or delete the cpm sync block entirely (cpm now syncs from
    Crest-IDE/CPM). The chsh sync block stays.
  - Version extraction `grep '^version' packages/cpm/Cargo.toml` dies
    with the move.
- `scripts/sync-to-packages.sh`
  - Same: drop section "2. Sync cpm" (binary paths under
    `packages/cpm/target/...`) once CPM repo owns syncing.
- `README.md` package table: update the CPM link from
  `packages/cpm` to `https://github.com/Crest-IDE/CPM`, note "(POSIX
  shell)" instead of "(Rust)".
- `packages/cpm/` itself: remove in a separate commit **after** the
  shell version is published and verified (kept untouched during this
  migration as the rollback path).

## 3. Crest-CLI (`/root/projects/Crest-CLI` — README-only today)

Its README plans to import CPM, rebrand to `crest` with a `cpm`
symlink/alias, and keep legacy commands. With the shell version:

- Vendoring becomes trivial: copy `bin/ lib/ commands/` (or fetch the
  tree at release time); no Cargo build in Crest-CLI CI.
- A `cpm` alias is a symlink to `bin/cpm` (already symlink-safe), and
  `crest` can be a thin dispatcher or a symlink farm — the shell
  entrypoint accepts being invoked under another name only for library
  resolution, not for command dispatch (argv[0] is ignored).
- Config path in its docs must change: `~/.config/cpm/config.toml` →
  `~/.config/cpm/config` (TOML auto-migrates with backup, so existing
  installs keep working).
- Its flagged issue ("ext commands must not require XBPS backend") is
  already fixed by the shell rewrite.
- `cpm ext package` / `cpm ext publish` (deterministic `.cpm` build +
  registry payload generation, `--submit`/`--watch` via `gh`) are now
  implemented in this repo's `lib/extension.sh`. Crest-CLI should vendor
  this tree as-is and add its IssueOps/editor commands on top without
  duplicating the build logic.

## 4. Crest-IDE app rootfs (no change required)

`setup-rootfs.sh` installs from the Crest-Packages repo
(`repository=https://crest-ide.github.io/Crest-Packages/aarch64`) and
only ensures `ncurses-*`; it never references `cpm` directly, so the
package swap is transparent once Crest-Packages publishes the new
template/files. Android-side consumers invoking `cpm` via the Void
rootfs terminal are unaffected (same CLI, same backend order).
