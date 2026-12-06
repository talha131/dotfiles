# pcloud/ — rclone backup of ~/pCloud to pCloud

`~/pCloud` is a local folder whose layout mirrors pCloud (`~/pCloud/X/Y` →
`pcloud:X/Y`). It holds only part of what is on pCloud (pCloud has ~217 GB;
locally it's mainly the Calibre library). This folder has the tooling that
uploads it with rclone (`pcloud:` remote, config at `~/.config/rclone/rclone.conf`).

| File                      | Role                                                     | Deployed as |
| ------------------------- | -------------------------------------------------------- | ----------- |
| `pcloud-sync.sh`          | Does the work. Modes: `mirror`, `push`, `all`, `check`, plus `--dry-run` | run in place from the repo |
| `Makefile`                | Manual runs + schedule management (`make` lists targets) | symlink `~/pCloud/Makefile` |
| `local.pcloud-sync.plist` | launchd agent: runs `pcloud-sync.sh all` every 5 h and at login | **copied** to `~/Library/LaunchAgents` by `make schedule` |

Editing `pcloud-sync.sh` or `Makefile` takes effect immediately. Editing the
plist needs `make schedule` (in `~/pCloud`) to reinstall it.

## The two sync modes — read before changing anything

- **`mirror`** runs `rclone sync` on each folder in `MIRRORED` (in
  `pcloud-sync.sh`). Local is the source of truth: deletes and renames
  propagate. Needed for Calibre, which renames book folders when metadata is
  edited (`copy` would pile up duplicates).
- **`push`** runs `rclone copy` on the rest of `~/pCloud`. It **never
  deletes** on pCloud, because local only holds part of it.

Never run `rclone sync` on the root of `~/pCloud` or on any folder not fully
present locally. It would delete everything on pCloud that's missing locally.

Safety nets in `mirror`: it refuses to run if the local folder is missing or
empty, and passes `--max-delete 200`. If a legitimate large cleanup trips
that limit, run once by hand with a higher limit rather than raising the
default.

## Adding a folder

- **Upload but never delete:** just put it in `~/pCloud` at the same path it has
  on pCloud. `push` picks it up.
- **Exact mirror:** the local copy must be complete. Add its path to `MIRRORED`,
  then `make dry` and read the deletes before the first real run.

## Failure reporting and logs

All in `~/Library/Logs/pcloud-sync/`:

- `sync.log`: rclone output for every run, plus `pcloud-sync:` marker lines
  (`start:` / `ok:` / `FAILED`). Rotated to `sync.log.1` at 5 MB.
- `last-error.log`: written when a run fails, deleted on the next success.
  Its existence is the "currently failing" flag that `make status` checks.
- `last-success`: timestamp of the last successful non-dry run.
- `launchd.log`: stdout/stderr of the launchd job. It only gets output if the
  script itself crashes, or when a run skips because another holds the lock.

On failure the script also exits 1 and shows a macOS notification via
`osascript` (it appears as coming from Script Editor; if none shows, allow
Script Editor in System Settings → Notifications).

## Gotchas (each one has bitten already)

- **Use `/usr/bin/stat`, not `stat`.** Homebrew's GNU coreutils is on the
  interactive `$PATH`, and GNU `stat -f` means "filesystem", not "format".
  Scripts run both from fish and from launchd's minimal `PATH`, so call macOS
  tools by absolute path.
- **No `--fast-list` on `push`.** With it, rclone lists all of pCloud
  (260k+ objects, ~1 min) before copying. Without it, rclone only walks
  folders that exist locally (under 1 s). Keep it on `mirror`/`check`, which
  are scoped to one folder.
- **Keep `~/pCloud` out of `~/Documents`, `~/Desktop` and `~/Downloads`.** macOS
  privacy protection (TCC) blocks launchd jobs from reading them unless
  `/bin/bash` gets Full Disk Access.
- **Lock:** `~/Library/Logs/pcloud-sync/lock/` (a dir holding the PID) stops
  manual and scheduled runs overlapping. The second run logs `skipped` and
  exits 0. Stale locks from killed runs are cleared automatically.
- **Calibre writes `metadata.db` while open.** A run during an edit can fail
  on that file. The next run retries. Not worth special handling.

## Checking it works

```fish
cd ~/pCloud
make status   # schedule state, last success, failing or not
make dry      # what a sync would change
make check    # mirrored folders match pCloud
make errors   # details of the current failure, if any
```
