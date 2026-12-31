#!/bin/sh
. "$(dirname "$0")/common.sh"

# Manual recovery: kill browser, restore stock cssInjections.js, clear lock,
# and restart Kindle UI.
log "=== manual restore requested ==="
rm -f "$LOCK_FILE"
restore_kindle_ui
eips 2 2 "Kindle UI and browser restored." >/dev/null 2>&1
sleep 1
