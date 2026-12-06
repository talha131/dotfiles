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

## Why it's built this way (decided 2026-12-06, don't re-propose)

- **Not the pCloud desktop app:** on macOS it needs a kernel extension, and on
  Apple Silicon that means Recovery mode and Reduced Security. Its Sync feature
  ships in the same app.
- **Not Google Drive:** it was considered because the desktop app syncs on its own
  without a kernel extension, but the user chose to keep everything on pCloud,
  where the other Calibre libraries already live (`pcloud:Books - Libraries/`).
- **Not a cloud-mounted folder for Calibre:** Calibre's `metadata.db` is
  SQLite and must be on a local disk. The library lives in `~/pCloud`, and
  rclone pushes a copy up.
- **`~/pCloud`, not `~/Documents/pCloud`:** see the macOS privacy (TCC) gotcha below.

## Things outside this repo that depend on it

- **Calibre's library path** is `~/pCloud/Books - Libraries/LibraryGeneral`
  (`library_path` in `~/Library/Preferences/calibre/global.py.json`). If
  `~/pCloud` or the library moves, switch the library in Calibre as well.
- **rclone remote `pcloud:`** in `~/.config/rclone/rclone.conf`. It's
  unencrypted, which the launchd job needs: an encrypted config would ask
  for a password and fail. If the token expires: `rclone config reconnect pcloud:`.
- **Installed plist** `~/Library/LaunchAgents/local.pcloud-sync.plist`, a
  copy made by `make schedule`.

## Testing a change

1. `make dry` to check what it would change.
2. `make sync`, then `make check` (expect `0 differences found`).
3. `make run-now`, wait, then `make status` (expect `last exit code = 0`,
   `last run: ok`). This proves it also works under launchd's minimal
   environment, not just from fish.
4. To test failure reporting, run `make check` while local and pCloud
   differ. It should exit 1, write `last-error.log` and show a notification.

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
