#!/bin/sh
. "$(dirname "$0")/common.sh"

# Open WeRead Kindle web edition in fullscreen with full-height layout fix.
# Exit fullscreen: short-press the Power button once.
launch_fullscreen "https://r.qq.com/" 1 0 0
