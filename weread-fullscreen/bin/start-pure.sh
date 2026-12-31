#!/bin/sh
. "$(dirname "$0")/common.sh"

# Pure fullscreen mode: hides Kindle top status bar & browser URL bar without
# modifying cssInjections.js at all.
# Exit fullscreen: short-press the Power button once.
launch_fullscreen "https://r.qq.com/" 0 0 0
