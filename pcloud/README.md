# pcloud — everything for pCloud

Two tools, both using rclone's `pcloud:` remote:

- **Backup sync** (`pcloud-sync.sh`, `Makefile`, launchd job): keeps `~/pCloud`
  uploaded to pCloud. Covered first, below.
- **[`my-pcloud-upload`](#my-pcloud-upload)**: uploads files to the Public Folder
  and prints direct share links.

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

## my-pcloud-upload

Uploads files to the pCloud **Public Folder** and prints a direct
(hotlinkable) `filedn.com` URL for each. Built to be called by other scripts
and Claude sessions, e.g. to replace large media in notes with links.

### Usage

```
my-pcloud-upload [--per-folder N] <file> [<file> ...]
```

- **stdout:** one `<local path>\t<url>` line per file, in input order —
  only for files that are uploaded **and** verified (a HEAD request to the
  public URL must return the local file's size).
- **stderr:** progress, plus `FAILED\t<local path>\t<reason>` per failure.
- **Exit status:** `0` only if every file succeeded, else `1`.

```fish
my-pcloud-upload clip.mp4 diagram.png
my-pcloud-upload ~/Pictures/trip/*.jpg > links.tsv
```

### Behaviour

- **Copies, never moves.** Delete local files yourself once the links are in
  place.
- **Folders:** files land in `Public Folder/share-NNN/`. When the newest
  folder holds `--per-folder` files (default 200), the next one is started.
  Counts are read from pCloud on each run, so there is no local state.
- **No listings:** every folder it uploads into gets an empty `index.html`
  (if missing), so the folder URL returns 404 instead of listing its files.
- **Names:** `<original stem>-<sha256[:8]><ext>`, case and characters kept
  (e.g. `Talk [dQw4w9WgXcQ].MP4` → `Talk [dQw4w9WgXcQ]-a3f9c2d1.MP4`, served
  as `Talk%20%5BdQw4w9WgXcQ%5D-a3f9c2d1.MP4`). The hash keeps same-named
  files from overwriting each other. The same content always maps to the same name,
  so re-running after a partial failure skips what's already there and
  returns the same URLs.
- **Bulk:** all files go up in one `rclone copy` (4 parallel transfers).
  Concurrent runs may push a folder slightly past the limit; harmless.
- Requires `rclone` with a `pcloud:` remote.

## Setting up on a new Mac

See the pcloud section in [`../SETUP.md`](../SETUP.md). For how the code works and
what to watch out for when changing it, see [`CLAUDE.md`](CLAUDE.md).
