#!/bin/bash
# pcloud-sync — back up ~/pCloud to pCloud with rclone.
# Run via `make` in ~/pCloud or by the local.pcloud-sync launchd job. See CLAUDE.md.
#
# Usage: pcloud-sync.sh <mode> [--dry-run]
#   mirror  Exact mirror of each folder in MIRRORED (deletes and renames propagate).
#   push    Copy everything else in ~/pCloud up to pCloud (never deletes anything there).
#   all     mirror, then push. This is what the scheduled job runs.
#   check   Verify the mirrored folders match pCloud.
#
# On failure: exits non-zero, shows a macOS notification, and writes the
# errors from that run to ~/Library/Logs/pcloud-sync/last-error.log.

set -uo pipefail

LOCAL="$HOME/pCloud"
REMOTE="pcloud:"
RCLONE=/opt/homebrew/bin/rclone

LOG_DIR="$HOME/Library/Logs/pcloud-sync"
LOG="$LOG_DIR/sync.log"
ERR_LOG="$LOG_DIR/last-error.log"
OK_STAMP="$LOG_DIR/last-success"
LOCK="$LOG_DIR/lock"
MAX_LOG_BYTES=$((5 * 1024 * 1024))

# Folders (relative to $LOCAL) where the local copy is complete and authoritative.
# These are mirrored exactly, so anything deleted locally is deleted on pCloud too.
MIRRORED=(
  "Books - Libraries/LibraryGeneral"
)

# Safety net: a mirror run refuses to delete more than this many files on pCloud.
MAX_DELETE=200

mode="${1:-}"
shift || true
extra=("$@")

mkdir -p "$LOG_DIR"

log() { printf '%s pcloud-sync: %s\n' "$(date '+%Y/%m/%d %H:%M:%S')" "$*" >>"$LOG"; }

notify_failure() {
  /usr/bin/osascript \
    -e 'on run argv' \
    -e 'display notification (item 1 of argv) with title "pCloud sync failed" sound name "Basso"' \
    -e 'end run' \
    "$1" >/dev/null 2>&1 || true
}

# --- single instance lock (manual and scheduled runs must not overlap) --------
if ! mkdir "$LOCK" 2>/dev/null; then
  if kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null; then
    echo "pcloud-sync: another run is in progress (pid $(cat "$LOCK/pid")), skipping." >&2
    log "skipped: another run in progress"
    exit 0
  fi
  rm -rf "$LOCK" && mkdir "$LOCK" # stale lock from a killed run
fi
echo $$ >"$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT

# --- log rotation ------------------------------------------------------------
if [ -f "$LOG" ] && [ "$(/usr/bin/stat -f %z "$LOG")" -gt "$MAX_LOG_BYTES" ]; then
  mv -f "$LOG" "$LOG.1"
fi

common=(
  --transfers 8 --checkers 16
  --exclude ".DS_Store" --exclude "._*"
  --exclude ".caltrash/**" --exclude ".calnotes/**"
  --log-file "$LOG" --log-level INFO
)
[ -t 1 ] && common+=(--progress)

failures=()

run_rclone() { # label, rclone args...
  local label="$1"; shift
  log "start: $label"
  "$RCLONE" "$@" "${common[@]}" ${extra[@]+"${extra[@]}"}
  local rc=$?
  if [ $rc -ne 0 ]; then
    log "FAILED (exit $rc): $label"
    failures+=("$label (exit $rc)")
  else
    log "ok: $label"
  fi
}

do_mirror() {
  local dir
  for dir in "${MIRRORED[@]}"; do
    # Never mirror an empty or missing folder: that would wipe it on pCloud.
    if [ ! -d "$LOCAL/$dir" ] || [ -z "$(ls -A "$LOCAL/$dir" 2>/dev/null)" ]; then
      log "FAILED: local folder missing or empty, refusing to mirror: $LOCAL/$dir"
      failures+=("$dir: local folder missing or empty")
      continue
    fi
    run_rclone "mirror $dir" sync "$LOCAL/$dir" "$REMOTE$dir" --fast-list --max-delete "$MAX_DELETE"
  done
}

do_push() {
  local excludes=(--exclude "/Makefile") dir # the Makefile symlink in ~/pCloud is tooling, not content
  for dir in "${MIRRORED[@]}"; do excludes+=(--exclude "/$dir/**"); done
  # No --fast-list: it would list all of pCloud; without it rclone only walks folders that exist locally.
  run_rclone "push $LOCAL" copy "$LOCAL" "$REMOTE" "${excludes[@]}"
}

do_check() {
  local dir
  for dir in "${MIRRORED[@]}"; do
    run_rclone "check $dir" check "$LOCAL/$dir" "$REMOTE$dir" --fast-list --one-way
  done
}

log_start_line=1
[ -f "$LOG" ] && log_start_line=$(($(wc -l <"$LOG") + 1))

case "$mode" in
  mirror) do_mirror ;;
  push)   do_push ;;
  all)    do_mirror; do_push ;;
  check)  do_check ;;
  *) echo "usage: $0 {mirror|push|all|check} [--dry-run]" >&2; exit 2 ;;
esac

if [ ${#failures[@]} -gt 0 ]; then
  {
    echo "pCloud sync failed at $(date '+%Y-%m-%d %H:%M:%S') (mode: $mode)"
    printf '  - %s\n' "${failures[@]}"
    echo
    echo "Errors from this run (full log: $LOG):"
    tail -n +"$log_start_line" "$LOG" | grep -E 'ERROR|FAILED|NOTICE' | tail -n 50
  } >"$ERR_LOG"
  cat "$ERR_LOG" >&2
  notify_failure "${failures[0]}$([ ${#failures[@]} -gt 1 ] && echo " (+$((${#failures[@]} - 1)) more)"). See $ERR_LOG"
  exit 1
fi

case " ${extra[*]-} " in
  *" --dry-run "*) ;;
  *) if [ "$mode" != check ]; then
       date '+%Y-%m-%d %H:%M:%S' >"$OK_STAMP"
       rm -f "$ERR_LOG" # last-error.log only exists while the latest run is failing
     fi ;;
esac
exit 0
