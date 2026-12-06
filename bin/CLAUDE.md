# bin/ — personal CLI scripts

Scripts here are on `$PATH` (added by `fish/config.fish` via
`fish_add_path ~/Developer/dotfiles/bin`), so they run as bare commands.

## Conventions

- **Naming:** user scripts are prefixed `my-*` (e.g. `my-transcribe`,
  `my-reddit-to-json`). No file extension. **Exceptions:** `gh` and `claude`
  deliberately omit the prefix because they *shadow* the real binaries (PATH
  order puts this dir ahead of Homebrew) rather than adding new commands.
- **Self-contained Python:** scripts use a `uv` script shebang
  (`#!/usr/bin/env -S uv run --script`) with PEP 723 inline dependencies
  (a `# /// script` block). `uv` provisions deps automatically — no venv, no
  `pip`, and the user runs them directly (not via `uv run`).
- **Lock files:** a script with dependencies gets a committed
  `<script>.lock` (`uv lock --script bin/<script>`), and declares
  `requires-python` (without it uv warns on every run once locked). Rerun
  `uv lock --script bin/<script>` after changing its dependency block.
- **Executable:** `chmod +x` any new script.
- **Docs:** document new scripts in `bin/README.md`.
- **Symlinks into topic folders:** a script that belongs with other tooling
  lives in that folder, and `bin/` holds a relative symlink to it so it stays
  on `$PATH`. Currently `my-pcloud-upload -> ../pcloud/my-pcloud-upload`.
  Docs live with the script (`pcloud/README.md`), not here.

## When a script breaks: check dependency drift first

Most breakages here came from something outside the script changing, not the
script's code. Before debugging the code, check these in order:

1. **An external service changed.** A cloud API moved or retired a model, or
   tightened a handshake (edge-tts's 403 on 2026-10-14). Test the service on
   its own (curl, or the tool alone) to separate it from the script.
2. **A package version changed.** Locked scripts only change via
   `uv lock --script --upgrade`; compare `git log -p bin/<script>.lock`. An
   unlocked script, a cleared uv cache or a new machine installs the newest
   release. google-genai 3.x switching to the v1 API is what made
   my-transcribe 404.
3. **A tool or interpreter on `$PATH` changed.** `uv tool list` and `which
   <tool>`; a Homebrew Python upgrade deleted the interpreter under the old
   pipx edge-tts. Tools should be uv tools built with `--managed-python`.

Fix forward (upgrade, or adapt the code to the new version) rather than
pinning older, and commit the updated lock. Update commands are in
`bin/README.md` → Updating.
