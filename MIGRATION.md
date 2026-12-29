# CPM Migration Report

Stages: independent repository migration (Crest-Tools → Crest-IDE/CPM)
and POSIX shell rewrite of CPM. The shell implementation sits on top of
the Rust baseline (`rust-baseline` tag / `main` parent history) in the
commit `feat(cpm): POSIX shell rewrite`; pushing is a separate step.

## Stage 1 — Repository migration (done, verified)

Source: `Crest-IDE/Crest-Tools` at `22751e9`, path `packages/cpm`.
Only 5 of the monorepo's 10 commits touch CPM:

| Original `Crest-Tools` SHA | New `Crest-IDE/CPM` SHA | Subject |
| --- | --- | --- |
| `1a24aad` | `34ffe54` | feat(cpm): migrate cpm package manager into Crest-Tools monorepo |
| `97ca42e` | `9703e30` | docs(cpm): add Apache-2.0 LICENSE and comprehensive README documentation |
| `d1216ae` | `91cfa1c` | feat(cpm): add config manager with banner toggle and settings options |
| `ee4dd1a` | `bf3247a` | branding CrestEditor |
| `4dffd1c` | `858c1b5` | feat: migrate cpm/chsh to Void Linux (xbps), rebrand to Crest-IDE, and add Crest-Packages sync workflow |

Method: local clone + `git filter-branch --subdirectory-filter
packages/cpm`, then pushed `main` and lightweight tag `rust-baseline`
(both at `858c1b5b4e568eb5aba430c250055f5294dead20`). Verified via the
GitHub API: branch/tag refs, all 5 commit authors (`Saish
<saishnotfound@gmail.com>`), dates and messages preserved; filtered tree
is byte-identical to `22751e9:packages/cpm` (16/16 file hashes match,
empty diff). `Crest-Tools` was never modified (clean,
`22751e9a4ea07f87377b3ef97fac637c46953f85`).

Note: the first CPM commit is a snapshot import into the monorepo, so no
pre-monorepo upstream history exists in either repository (checked:
`crestcode/cpm` returns 404). If an older CPM clone surfaces later, it
can be grafted.

## Stage 2 — POSIX shell rewrite

New files (untracked working-tree changes):

- `bin/cpm` — entry point: library resolution (symlink-safe), top-level
  parse, help/version pre-scan, config load, banner, backend dispatch.
- `lib/core.sh` — temp workspace (`$TMPDIR/cpm.$$`, trap-cleaned),
  trim/lowercase/boolean parsers, JSON escaping, TSV sanitizing.
- `lib/ui.sh` — banner, `[TAG]`/`[✓]`/`[✗]`/`[!]` messages, confirm
  prompt, human sizes, plain aligned tables with optional color.
- `lib/config.sh` — `key=value` config; safe TOML migration (backup to
  `<file>.bak[.N]` first, atomic temp+rename write, original untouched
  on failure, in-memory fallback with a stderr warning).
- `lib/backend.sh` — detection order unchanged (native `xbps-install` →
  `~/login-void.sh` → `proot-distro`); output/interactive runners;
  single-quote `shell_escape` for the login-void `-c` interface (no
  `eval` anywhere); centralized `split_pkg_version` and
  `parse_xbps_dry_run` (awk implementation of the Rust rules).
- `lib/package.sh` — install/remove/update/upgrade/search/list flows:
  dry-run → preview (sizes from the dry-run columns) → confirm →
  execute. Search keeps the Rust quirk where a silent failure (no
  stdout, no stderr) prints "No packages found" and exits 0.
- `lib/extension.sh` — `ext list/new/remove`; manifest read via `jq`
  when present, pure-awk fallback otherwise; atomic manifest writes;
  id-to-path escape validation (`/`, `.`, `..` rejected).
- `commands/*.sh` — per-command argument parsing preserving argument
  boundaries (rotation loops, `--` support, combined `-sy`, `--no-banner`
  anywhere). Usage errors exit `2` (clap-compatible).

### CLI compatibility

Preserved: all subcommands, `-s/--simulate`, `-y/--yes`, `--no-banner`,
`-h/--help`, `-V/--version`, `config` keys and aliases
(`banner/yes/colors/hints`), `ext` storage paths and manifest format,
backend detection order and error message, banner/text-filter formats.

Intentional fixes (deviations from the Rust build):

1. **Exit codes**: XBPS/config/extension failures now exit non-zero
   (XBPS status propagated; usage errors `2`). The Rust version returned
   `0` in most failure paths. User-declined confirmations still exit `0`.
2. **`ext` commands no longer require an XBPS backend** (Rust detected
   the backend before dispatching `ext`; already flagged in Crest-CLI).
3. **Extension id validation** rejects path separators (Rust allowed
   `../` escapes in `ext remove`).
4. **Config format**: TOML → `key=value` with automatic backup/migration
   (see `lib/config.sh` header; default path changes from
   `.../cpm/config.toml` to `.../cpm/config`).
5. Tables are plain aligned text instead of box-drawing; the `update`
   spinner is a one-line stderr note on TTYs only. `show_hints` remains
   a stored setting with no current effect (same as Rust).

### Known limitations

- Dry-run parsing keeps the Rust column assumptions
  (`<pkgver> <action> <arch> <repo> <installed> <download>`); if XBPS
  changes this format, sizes silently become 0 (identical to Rust).
- `split_pkg_version` and column widths count bytes in non-UTF-8
  locales (package names are ASCII; extension descriptions may pad
  slightly off in exotic locales).
- The awk manifest fallback handles standard JSON string fields;
  `jq` (when present) is authoritative. Control characters other than
  `\n/\r/\t` in extension names are not `\uXXXX`-escaped on write.
- Colors are emitted only on a TTY (plus `NO_COLOR`/`TERM=dumb`
  handling); piped output is plain, matching `colored` crate behavior.
- No IssueOps / publishing / registry features (explicitly out of scope;
  `commands/` is structured so they can be added later).

## Rollback

- Git: `git checkout rust-baseline` restores the exact Rust source.
- Monorepo: `Crest-Tools/packages/cpm` is untouched at `22751e9`.
- Users: deleting `~/.config/cpm/config` and restoring
  `config.toml.bak`→`config.toml` returns to the Rust config format;
  extension directories are format-identical either way.

## Next step (requires separate authorization)

Push the shell commit to `main` (separate authorization), then do the
integration changes in INTEGRATION.md.
