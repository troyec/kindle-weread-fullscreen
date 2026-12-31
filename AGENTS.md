# Agent Quick-Install Guide (`kindle-weread-fullscreen`)

This document is an executable runbook for AI coding agents (Claude Code, Codex, Antigravity, Cursor, etc.) installing **WeRead Fullscreen (KUAL extension)** onto a user's USB-connected Kindle.

## Target Compatibility
- **Verified**: Kindle Paperwhite 4 (KPW4), firmware `5.10.1.3` (Mesquite/WebKit browser).
- **Expected compatible**: Jailbroken Kindles running KUAL on Mesquite browser firmware (`5.10.x` – `5.15.x`).
- **Not for `5.16.4+` Chromium Kindles**: Those should use `mitchellurgero/kindle-shortcut-browser` instead.
- **Required on Kindle**: KUAL installed (`/extensions` directory exists on the Kindle USB volume).

## Hard Rules for Agents
1. **Never leave macOS AppleDouble (`._*`) or `.DS_Store` files** inside `extensions/weread-fullscreen/` (macOS creates them on FAT32 when extracting downloaded zips and they can break KUAL).
2. **Always use the Release zip** (`weread-fullscreen-v1.0.0.zip` or `latest` asset) rather than copying `.git`, `README.md`, or `LICENSE` into `extensions/`.
3. **Always `sync` / flush before telling the user to eject** the Kindle.
4. **Never instruct the user to long-press the power button** for normal exit (long-press forces a hardware reboot; normal exit is a **single short press** of the power button).
5. **Never upload or share** the user's personal Kindle logs (`weread-fullscreen.log`) or screenshots (`weread-fullscreen-*.png`).

---

## Step 1: Detect Mounted Kindle & Verify KUAL

### macOS
```bash
KINDLE_VOL="/Volumes/Kindle"
test -d "$KINDLE_VOL" || { echo "ERROR: Kindle is not mounted at $KINDLE_VOL"; exit 1; }
test -d "$KINDLE_VOL/extensions" || { echo "ERROR: $KINDLE_VOL/extensions not found (is KUAL installed?)"; exit 1; }
```

### Linux
```bash
KINDLE_VOL="$(lsblk -o MOUNTPOINT,LABEL -nr | awk '$2=="Kindle"{print $1; exit}')"
test -n "$KINDLE_VOL" && test -d "$KINDLE_VOL/extensions" || { echo "ERROR: Kindle with /extensions not found"; exit 1; }
```

### Windows (PowerShell)
```powershell
$vol = Get-Volume | Where-Object { $_.FileSystemLabel -eq 'Kindle' } | Select-Object -First 1
if (-not $vol) { throw "Kindle USB drive not found" }
$kindleRoot = "$($vol.DriveLetter):\"
if (-not (Test-Path "$kindleRoot\extensions")) { throw "extensions folder not found (is KUAL installed?)" }
```

If the Kindle is not detected, ask the user to connect it via USB data cable and unlock the screen, then re-run Step 1.

---

## Step 2: Download Latest Release & Install Cleanly

### macOS (recommended)
```bash
set -e
KINDLE_VOL="/Volumes/Kindle"
TMP_ZIP="/tmp/weread-fullscreen-latest.zip"
ASSET_URL="$(curl -fsSL https://api.github.com/repos/troyec/kindle-weread-fullscreen/releases/latest \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print([a["browser_download_url"] for a in d["assets"] if a["name"].endswith(".zip")][0])')"

rm -f "$TMP_ZIP"
curl -fsSL "$ASSET_URL" -o "$TMP_ZIP"

rm -rf "$KINDLE_VOL/extensions/weread-fullscreen"
COPYFILE_DISABLE=1 unzip -q "$TMP_ZIP" -d "$KINDLE_VOL/extensions/"
rm -f "$TMP_ZIP"

# CRITICAL on macOS FAT32: remove AppleDouble & Finder metadata files
find "$KINDLE_VOL/extensions/weread-fullscreen" \( -name '._*' -o -name '.DS_Store' \) -delete
sync
```

### Linux
```bash
set -e
TMP_ZIP="/tmp/weread-fullscreen-latest.zip"
ASSET_URL="$(curl -fsSL https://api.github.com/repos/troyec/kindle-weread-fullscreen/releases/latest \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print([a["browser_download_url"] for a in d["assets"] if a["name"].endswith(".zip")][0])')"

rm -f "$TMP_ZIP"
curl -fsSL "$ASSET_URL" -o "$TMP_ZIP"

rm -rf "$KINDLE_VOL/extensions/weread-fullscreen"
unzip -q "$TMP_ZIP" -d "$KINDLE_VOL/extensions/"
rm -f "$TMP_ZIP"
sync
```

### Windows (PowerShell)
```powershell
$rel = Invoke-RestMethod "https://api.github.com/repos/troyec/kindle-weread-fullscreen/releases/latest"
$zipUrl = ($rel.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1).browser_download_url
$tmpZip = Join-Path $env:TEMP "weread-fullscreen-latest.zip"

Invoke-WebRequest -Uri $zipUrl -OutFile $tmpZip
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "$kindleRoot\extensions\weread-fullscreen"
Expand-Archive -Path $tmpZip -DestinationPath "$kindleRoot\extensions" -Force
Remove-Item -Force $tmpZip
```

> **Fallback (if GitHub API rate-limits)**: use the direct pinned asset URL:
> `https://github.com/troyec/kindle-weread-fullscreen/releases/download/v1.0.0/weread-fullscreen-v1.0.0.zip`

---

## Step 3: Verify Installation

Run this verification before telling the user to eject (macOS / Linux):
```bash
set -e
EXT="$KINDLE_VOL/extensions/weread-fullscreen"
for rel in \
  config.xml \
  menu.json \
  assets/weread-patch.js \
  bin/common.sh \
  bin/start-weread.sh \
  bin/start-last.sh \
  bin/start-pure.sh \
  bin/restore.sh \
  bin/test-autoexit.sh \
  bin/test-reader.sh; do
  test -f "$EXT/$rel" || { echo "MISSING: $rel"; exit 1; }
done

BAD="$(find "$EXT" \( -name '._*' -o -name '.DS_Store' \))"
test -z "$BAD" || { echo "UNEXPECTED METADATA FILES: $BAD"; exit 1; }

python3 -m json.tool "$EXT/menu.json" >/dev/null
python3 -c 'import xml.etree.ElementTree as ET, sys; ET.parse(sys.argv[1])' "$EXT/config.xml"
echo "INSTALL VERIFIED OK"
```

---

## Step 4: Eject & Hand Off to User

Tell the user:
1. Safely eject the Kindle (macOS: `diskutil eject /Volumes/Kindle` if the user wants the agent to eject it) and unplug USB.
2. If not already signed into WeRead on this Kindle, open the normal built-in browser once to `https://r.qq.com/` and scan the QR code to sign in first.
3. Open **KUAL → 微信读书全屏 → 启动全屏微信读书**.
4. **To exit fullscreen**: **short-press the Power button once** (do not hold). Remember to exit back to the Kindle home screen before putting the Kindle away so it can sleep normally.

---

## Troubleshooting & Recovery (for Agents)

- **Inspect logs** (after reconnecting Kindle via USB):
  - Main log: `<Kindle>/weread-fullscreen.log`
  - Power key events: `<Kindle>/weread-fullscreen-evtest.log`
  - Test screenshots (if user ran a test menu item): `<Kindle>/weread-fullscreen-test.png`, `<Kindle>/weread-fullscreen-reader.png`
- **USB emergency exit** (if Kindle is stuck in fullscreen while plugged in):
  ```bash
  touch "$KINDLE_VOL/weread-exit" && sync
  ```
- **Restore stock browser & UI**: Instruct the user to run **KUAL → 微信读书全屏 → 恢复 Kindle 界面与浏览器** (or reboot the Kindle; the extension automatically restores `/var/local/mesquite/browser/javascripts/cssInjections.js` on exit/restore).
- **Uninstall completely**:
  ```bash
  rm -rf "$KINDLE_VOL/extensions/weread-fullscreen"
  rm -f "$KINDLE_VOL"/weread-fullscreen*.log "$KINDLE_VOL"/weread-fullscreen*.txt "$KINDLE_VOL"/weread-fullscreen*.png
  sync
  ```
