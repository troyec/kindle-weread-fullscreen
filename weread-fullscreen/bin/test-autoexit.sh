#!/bin/sh
. "$(dirname "$0")/common.sh"

# Safe verification test: opens WeRead fullscreen, captures screenshot +
# diagnostics at 12s, and automatically restores Kindle UI at 30s.
log "=== auto-exit test requested (capture 12s, exit 30s) ==="
launch_fullscreen "https://r.qq.com/" 1 30 12
