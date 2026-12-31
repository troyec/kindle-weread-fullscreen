#!/bin/sh
. "$(dirname "$0")/common.sh"

# Resume the last visited page (e.g. an open book reader page), capture
# screenshot + diagnostics at 12s to /mnt/us/weread-fullscreen-reader.png,
# and automatically exit at 22s.
log "=== reader page test requested (capture 12s, exit 22s) ==="
launch_fullscreen "" 1 22 12 "reader"
