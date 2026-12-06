# ~/pCloud — local staging area that backs up to pCloud with rclone.
# Folder layout here matches pCloud: ~/pCloud/X/Y  ->  pcloud:X/Y
# Mirrored folders (exact copies, deletes propagate) are listed in pcloud-sync.sh.
#
# Lives in dotfiles/pcloud/; ~/pCloud/Makefile is a symlink to it. HERE resolves
# the symlink so the script and plist are found next to the real Makefile.

HERE    := $(dir $(realpath $(firstword $(MAKEFILE_LIST))))
SYNC    := /bin/bash $(HERE)pcloud-sync.sh
LABEL   := local.pcloud-sync
PLIST   := $(HOME)/Library/LaunchAgents/$(LABEL).plist
LOGDIR  := $(HOME)/Library/Logs/pcloud-sync
DOMAIN  := gui/$(shell id -u)

.DEFAULT_GOAL := help
.PHONY: help sync mirror push dry check status log errors schedule unschedule run-now

help:  ## Show this help
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-11s %s\n", $$1, $$2}'

sync:  ## Mirror the libraries, then upload everything else (same as the scheduled job)
	@$(SYNC) all

mirror:  ## Only mirror the libraries (deletes/renames propagate to pCloud)
	@$(SYNC) mirror

push:  ## Only upload other files (never deletes on pCloud)
	@$(SYNC) push

dry:  ## Preview what `make sync` would change, without changing anything
	@$(SYNC) all --dry-run

check:  ## Verify the mirrored libraries match pCloud
	@$(SYNC) check

status:  ## Show schedule state, last success, and whether the last run failed
	@launchctl print $(DOMAIN)/$(LABEL) 2>/dev/null | awk '/^\t(state|runs|last exit code|run interval) =/ {sub(/^\t/, "  schedule "); print}' | grep . || echo "  schedule: not installed (run: make schedule)"
	@printf '  last success: '; cat $(LOGDIR)/last-success 2>/dev/null || echo never
	@if [ -f $(LOGDIR)/last-error.log ]; then echo "  LAST RUN FAILED — see: make errors"; else echo "  last run: ok"; fi

log:  ## Show the last 40 lines of the sync log
	@tail -n 40 $(LOGDIR)/sync.log

errors:  ## Show errors from the most recent failed run
	@cat $(LOGDIR)/last-error.log 2>/dev/null || echo "No failures. The last run succeeded."

schedule:  ## Install/refresh the 5-hourly background job (also runs it once now)
	@mkdir -p $(HOME)/Library/LaunchAgents $(LOGDIR)
	@launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null || true
	@cp $(HERE)$(LABEL).plist $(PLIST)
	@launchctl bootstrap $(DOMAIN) $(PLIST)
	@echo "  installed $(PLIST)"

unschedule:  ## Remove the background job
	@launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null || true
	@rm -f $(PLIST)
	@echo "  removed $(LABEL)"

run-now:  ## Trigger the scheduled job immediately (in the background)
	@launchctl kickstart $(DOMAIN)/$(LABEL)
