# pcloud — backing up ~/pCloud to pCloud

`~/pCloud` holds files that live on pCloud, in the same folder layout:
`~/pCloud/Books - Libraries/LibraryGeneral` is uploaded to
`pcloud:Books - Libraries/LibraryGeneral`. Uploading is done by rclone, by hand
with `make` or automatically every 5 hours. There is no pCloud app and no
kernel extension.

Everything here is live: `~/pCloud/Makefile` is a symlink to this folder's
`Makefile`, and the background job runs `pcloud-sync.sh` straight from this
folder. Edit, save, and the next run uses it.

## Everyday commands

Run these in `~/pCloud` (or anywhere with `make -C ~/pCloud <target>`):

| Command           | What it does                                                         |
| ----------------- | -------------------------------------------------------------------- |
| `make`            | List all commands                                                    |
| `make dry`        | Preview what a sync would upload or delete. Changes nothing.         |
| `make sync`       | Sync now (same as the scheduled job)                                 |
| `make check`      | Confirm the mirrored folders match pCloud exactly                    |
| `make status`     | Is the schedule installed? When was the last success? Is it failing? |
| `make errors`     | What went wrong in the last failed run                               |
| `make log`        | The last 40 lines of the log                                         |
| `make run-now`    | Kick off the scheduled job in the background                         |
| `make schedule`   | Install or reload the 5-hourly job                                   |
| `make unschedule` | Remove the job                                                       |

## When it runs

- Every 5 hours while you're logged in
- At login, which also restarts the 5-hour countdown
- Once on wake, if a run was due while the Mac slept (missed runs don't pile up)
- Once right away whenever you run `make schedule`

Manual runs don't reset the timer. If two runs overlap, the second one skips.

**To change the interval:** edit `StartInterval` (in seconds) in
`local.pcloud-sync.plist`, for example `7200` for every 2 hours. Then run `make schedule`
to reload it. `make status` shows the current `run interval`.

## Adding a folder

First decide which kind of folder it is.

### Upload only (the default)

The file stays on pCloud even if you delete it locally. Use this when your
Mac holds only part of that pCloud folder, or you just want to drop files in
and have them uploaded.

1. Create the folder in `~/pCloud` at the **same path it has on pCloud**.
   Check the path first with `rclone lsd "pcloud:Some Folder"`.
2. Put files in it.
3. `make dry`, then `make sync`, or wait for the next scheduled run.

Nothing to edit: every folder in `~/pCloud` that isn't mirrored is
upload-only.

### Mirror (exact copy)

pCloud matches your Mac exactly. Deleting or renaming a file locally deletes
or renames it on pCloud too. Use this for folders that are **complete on
your Mac** and change in place, like a Calibre library, which renames book
folders whenever you edit a title or author.

1. Make sure the local folder is complete. Anything on pCloud that isn't
   in the local folder will be **deleted** from pCloud.
2. Open `pcloud-sync.sh` and add the folder's path (relative to `~/pCloud`) to
   `MIRRORED`:
   ```bash
   MIRRORED=(
     "Books - Libraries/LibraryGeneral"
     "Books - Libraries/LibraryProgrammers"
   )
   ```
3. Run `make dry` and **read the `Deleted` lines** in `make log`. They should be
   only files you meant to remove.
4. `make sync`, then `make check`.
5. Commit the change to the dotfiles repo.

To stop mirroring a folder, remove it from `MIRRORED`. It becomes upload-only
and nothing on pCloud is deleted.

### Safety limits on mirrors

- A mirror run **refuses to start** if the local folder is missing or empty,
  so a moved or unmounted folder can't wipe pCloud.
- It **refuses to delete more than 200 files** in one run. If you really did
  delete that many, do one run with a higher limit:
  ```fish
  /bin/bash ~/Developer/dotfiles/pcloud/pcloud-sync.sh mirror --max-delete 2000
  ```
- Deleted files go to the pCloud trash, so they can be restored from the
  pCloud website for a while.

## When something fails

You get a **"pCloud sync failed"** notification, and `make status` says
`LAST RUN FAILED`. Then:

```fish
make errors   # what failed and the error lines from that run
make log      # more context
```

Logs are in `~/Library/Logs/pcloud-sync/`:

| File             | Contains                                                      |
| ---------------- | ------------------------------------------------------------- |
| `sync.log`       | Every run: each file uploaded/deleted, plus start/ok/FAILED lines. Rotated at 5 MB to `sync.log.1`. |
| `last-error.log` | Only exists while the latest run is failing. Deleted on the next success. |
| `last-success`   | Time of the last successful run                               |
| `launchd.log`    | Only if the script itself crashed, or a run skipped because another was running |

Common causes: no internet, pCloud login expired (`rclone config reconnect
pcloud:`), or Calibre writing `metadata.db` mid-upload (the next run fixes
that on its own).

If no notification shows up, allow **Script Editor** in System Settings →
Notifications.

## Setting up on a new Mac

See the pcloud section in [`../SETUP.md`](../SETUP.md). For how the code works and
what to watch out for when changing it, see [`CLAUDE.md`](CLAUDE.md).
