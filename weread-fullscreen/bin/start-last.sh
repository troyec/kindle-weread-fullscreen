#!/bin/sh
. "$(dirname "$0")/common.sh"

# Resume the browser's last visited page in fullscreen with full-height layout fix.
# Exit fullscreen: short-press the Power button once.
launch_fullscreen "" 1 0 0
