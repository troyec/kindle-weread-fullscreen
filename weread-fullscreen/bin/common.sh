#!/bin/sh
# WeRead Fullscreen Launcher for Kindle Paperwhite 4 (PW4) - Firmware 5.10.1.3
#
# Inspired by:
#   - https://github.com/mitchellurgero/kindle-shortcut-browser (lifecycle design)
#   - https://github.com/1RandomDev/kindle-kual-fullmesquite (pre-5.16.4 Mesquite approach)
#
# Why kindle-shortcut-browser cannot run directly on 5.10.1.3:
#   That project requires firmware 5.16.4+ and runs /usr/bin/chromium/bin/kindle_browser
#   with --content-shell-hide-toolbar. Firmware 5.10.1.3 has no Chromium; its built-in
#   browser is Mesquite/WebKit (com.lab126.browser).
#
# How this extension works on PW4 5.10.1.3:
#   1. Acquires a PID lock so double-tapping KUAL never spawns conflicting sessions.
#   2. Sets preventScreenSaver=1 BEFORE stopping lab126_gui (so the power button
#      exits fullscreen cleanly instead of suspending the Kindle mid-session).
#   3. Optionally installs our temporary WeRead full-height patch into
#      /var/local/mesquite/browser/javascripts/cssInjections.js (backed up first,
#      always restored on exit) so WeRead uses all 1448px instead of leaving a
#      468px blank area at the bottom.
#   4. Stops lab126_gui (which removes the 58px status bar + 106px URL/search bar).
#   5. Launches app://com.lab126.browser?view=https://r.qq.com/ (or last page).
#   6. Watches ALL power-button evdev devices (event0 + event1 on PW4) plus
#      powerd goingToScreenSaver and USB emergency exit file (/mnt/us/weread-exit).
#   7. On exit: kills browser -> restores stock cssInjections.js -> restarts
#      lab126_gui -> restores preventScreenSaver=0 -> releases lock.

PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export PATH
export DISPLAY="${DISPLAY:-:0.0}"

HANDLER_ID="com.lab126.browser"
EXT_DIR="$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)"
LOG_FILE="/mnt/us/weread-fullscreen.log"
EVT_LOG="/mnt/us/weread-fullscreen-evtest.log"
EVT_EVENT_LOG="/mnt/us/weread-fullscreen-power-event.log"

LOCK_FILE="/tmp/weread-fullscreen.lock"
EXIT_FLAG="/tmp/weread-fullscreen-exit"
HOST_EXIT_FLAG="/mnt/us/weread-exit"
HOST_EXIT_FLAG_ALT="/mnt/us/fullbrowser-exit"

BROWSER_DIR="/var/local/mesquite/browser"
CSSINJECT_FILE="$BROWSER_DIR/javascripts/cssInjections.js"
CSSINJECT_BACKUP="$BROWSER_DIR/javascripts/cssInjections.js.weread-orig"
CSSINJECT_TMP="/tmp/weread-cssInjections.tmp"
CSSINJECT_PATCH="$EXT_DIR/assets/weread-patch.js"
PATCH_MARKER="weread-fullscreen-patch"
PATCH_BEGIN="=== BEGIN weread-fullscreen-patch ==="
PATCH_END="=== END weread-fullscreen-patch ==="
LEGACY_MARKER="fullscreenbrowser-cssinject"

if [ -d /etc/upstart ]; then
    export INIT_TYPE="upstart"
    if [ -f /etc/upstart/functions ]; then
        . /etc/upstart/functions
    fi
else
    export INIT_TYPE="sysv"
    if [ -f /etc/rc.d/functions ]; then
        . /etc/rc.d/functions
    fi
fi

log() {
    printf '%s [pid=%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$*" >> "$LOG_FILE" 2>/dev/null
}

refresh_screen() {
    eips -c >/dev/null 2>&1
    eips -c >/dev/null 2>&1
}

acquire_lock() {
    if [ -f "$LOCK_FILE" ]; then
        old_pid="$(tr -cd '0-9' < "$LOCK_FILE" 2>/dev/null)"
        if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
            log "already running (pid=$old_pid); ignoring duplicate launch"
            return 1
        fi
        rm -f "$LOCK_FILE"
    fi
    printf '%s\n' "$$" > "$LOCK_FILE"
    return 0
}

release_lock() {
    if [ -f "$LOCK_FILE" ]; then
        cur_pid="$(tr -cd '0-9' < "$LOCK_FILE" 2>/dev/null)"
        if [ -z "$cur_pid" ] || [ "$cur_pid" = "$$" ]; then
            rm -f "$LOCK_FILE"
        fi
    fi
}

# Scan /proc/bus/input/devices for all power-key capable input devices.
# On PW4 this discovers both event0 (snvs-powerkey) and event1 (bd71827-power).
get_power_devices() {
    awk '
        /^N: Name=/ { name = tolower($0) }
        /^H: Handlers=/ {
            if (name ~ /snvs|pwrkey|power|gpio-keys/) {
                for (i = 1; i <= NF; i++) {
                    if ($i ~ /^event[0-9]+$/) {
                        d = $i
                        sub(/^event/, "", d)
                        devs[d] = 1
                    }
                }
            }
        }
        END {
            for (d in devs) {
                print "/dev/input/event" d
            }
        }
    ' /proc/bus/input/devices 2>/dev/null
}

browser_pid() {
    gdbus call -y -d org.freedesktop.DBus -o / -m \
        org.freedesktop.DBus.GetConnectionUnixProcessID "$HANDLER_ID" 2>/dev/null |
        awk '{print $2}' | tr -cd '0-9'
}

browser_alive() {
    [ -n "$(browser_pid)" ] && return 0
    for p in /proc/[0-9]*; do
        [ -r "$p/cmdline" ] || continue
        cmd="$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)"
        case "$cmd" in
            *"/usr/bin/mesquite"*"com.lab126.browser"*) return 0 ;;
        esac
    done
    return 1
}

close_browser() {
    bp="$(browser_pid)"
    if [ -z "$bp" ]; then
        for p in /proc/[0-9]*; do
            [ -r "$p/cmdline" ] || continue
            cmd="$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)"
            case "$cmd" in
                *"/usr/bin/mesquite"*"com.lab126.browser"*)
                    bp="${p#/proc/}"
                    break
                    ;;
            esac
        done
    fi
    if [ -n "$bp" ]; then
        log "closing browser pid: $bp"
        kill "$bp" >/dev/null 2>&1
        usleep 400000
        kill -9 "$bp" >/dev/null 2>&1
        usleep 300000
    fi
}

is_css_patched() {
    f="$1"
    [ -f "$f" ] || return 1
    grep -q "$PATCH_MARKER" "$f" 2>/dev/null && return 0
    grep -q "$LEGACY_MARKER" "$f" 2>/dev/null && return 0
    return 1
}

unmount_if_mounted() {
    target="$1"
    if grep -q " $target " /proc/mounts 2>/dev/null; then
        umount "$target" 2>/dev/null || umount -l "$target" 2>/dev/null
        usleep 200000
        log "unmounted stale bind mount on $target"
    fi
}

strip_patch_block() {
    src="$1"
    dst="$2"
    awk -v b="$PATCH_BEGIN" -v e="$PATCH_END" '
        index($0, b) > 0 { skip = 1; next }
        index($0, e) > 0 { skip = 0; next }
        !skip { print }
    ' "$src" > "$dst" 2>/dev/null
}

prepare_cssinject() {
    if [ ! -f "$CSSINJECT_FILE" ]; then
        log "WARNING: $CSSINJECT_FILE not found; skipping WeRead layout patch"
        return 1
    fi
    if [ ! -f "$CSSINJECT_PATCH" ] || ! grep -q "$PATCH_BEGIN" "$CSSINJECT_PATCH" 2>/dev/null; then
        log "WARNING: valid patch snippet missing; skipping WeRead layout patch"
        return 1
    fi

    unmount_if_mounted "$CSSINJECT_FILE"

    # Save a pristine stock backup of the device's own cssInjections.js if not yet saved.
    if [ ! -f "$CSSINJECT_BACKUP" ] || is_css_patched "$CSSINJECT_BACKUP"; then
        if is_css_patched "$CSSINJECT_FILE"; then
            if grep -q "$PATCH_BEGIN" "$CSSINJECT_FILE" 2>/dev/null; then
                if strip_patch_block "$CSSINJECT_FILE" "$CSSINJECT_TMP" && [ -s "$CSSINJECT_TMP" ]; then
                    cp "$CSSINJECT_TMP" "$CSSINJECT_BACKUP" 2>/dev/null || { rm -f "$CSSINJECT_TMP"; return 1; }
                    rm -f "$CSSINJECT_TMP"
                    log "recovered pristine backup by stripping existing patch block"
                else
                    rm -f "$CSSINJECT_TMP"
                    log "ERROR: failed to strip existing patch block"
                    return 1
                fi
            else
                log "ERROR: cssInjections.js already patched with unknown format and no backup exists"
                return 1
            fi
        else
            cp -p "$CSSINJECT_FILE" "$CSSINJECT_BACKUP" 2>/dev/null || return 1
            log "backed up stock cssInjections.js"
        fi
    fi

    # Dynamically inject our WeRead patch right after `b.cssInjector.styles = styles;`
    # so any Mesquite firmware's stock rules are preserved verbatim.
    if awk -v patchfile="$CSSINJECT_PATCH" '
        {
            print
            if (!inserted && $0 ~ /b\.cssInjector\.styles[ \t]*=[ \t]*styles;/) {
                while ((getline pline < patchfile) > 0) {
                    print pline
                }
                close(patchfile)
                inserted = 1
            }
        }
        END {
            if (!inserted) exit 2
        }
    ' "$CSSINJECT_BACKUP" > "$CSSINJECT_TMP" 2>/dev/null && [ -s "$CSSINJECT_TMP" ]; then
        if cp "$CSSINJECT_TMP" "$CSSINJECT_FILE" 2>/dev/null; then
            rm -f "$CSSINJECT_TMP"
            log "installed WeRead full-height & scrollbar patch"
            return 0
        fi
    fi
    rm -f "$CSSINJECT_TMP"
    log "ERROR: failed to inject WeRead patch into $CSSINJECT_FILE"
    return 1
}

restore_cssinject() {
    unmount_if_mounted "$CSSINJECT_FILE"
    unmount_if_mounted "$BROWSER_DIR/config.xml"
    unmount_if_mounted "$BROWSER_DIR/index.html"

    if is_css_patched "$CSSINJECT_FILE"; then
        if [ -f "$CSSINJECT_BACKUP" ] && ! is_css_patched "$CSSINJECT_BACKUP"; then
            if cp -p "$CSSINJECT_BACKUP" "$CSSINJECT_FILE" 2>/dev/null; then
                log "restored stock cssInjections.js from local backup"
                return 0
            fi
        fi
        if grep -q "$PATCH_BEGIN" "$CSSINJECT_FILE" 2>/dev/null; then
            if strip_patch_block "$CSSINJECT_FILE" "$CSSINJECT_TMP" && [ -s "$CSSINJECT_TMP" ]; then
                if cp "$CSSINJECT_TMP" "$CSSINJECT_FILE" 2>/dev/null; then
                    rm -f "$CSSINJECT_TMP"
                    log "restored stock cssInjections.js by stripping patch block"
                    return 0
                fi
            fi
            rm -f "$CSSINJECT_TMP"
        fi
        log "WARNING: could not restore cssInjections.js"
        return 1
    fi
    return 0
}

stop_kindle_gui() {
    log "stopping lab126_gui"
    if [ "${INIT_TYPE:-upstart}" = "sysv" ]; then
        /etc/init.d/framework stop >/dev/null 2>&1
    else
        trap '' TERM
        stop lab126_gui >/dev/null 2>&1
        usleep 1250000
        trap - TERM
    fi
}

start_kindle_gui() {
    log "starting lab126_gui"
    cd / 2>/dev/null || true
    if [ "${INIT_TYPE:-upstart}" = "sysv" ]; then
        /etc/init.d/framework start >/dev/null 2>&1
    else
        start lab126_gui >/dev/null 2>&1
    fi
    i=0
    while [ "$i" -lt 24 ]; do
        if pidof pillowd >/dev/null 2>&1; then
            break
        fi
        usleep 500000
        i=$((i + 1))
    done
    lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1
    if pidof pillowd >/dev/null 2>&1; then
        log "Kindle UI restored (pillowd up)"
    else
        log "WARNING: pillowd not detected yet; UI may still be initializing"
    fi
}

restore_kindle_ui() {
    killall evtest >/dev/null 2>&1
    rm -f "$EXIT_FLAG"
    close_browser
    restore_cssinject

    # If powerd left active state (e.g. screensaver triggered), wake it first.
    state_lc="$(lipc-get-prop com.lab126.powerd state 2>/dev/null |
        tr 'A-Z' 'a-z' | tr -d '\r\n')"
    case "$state_lc" in
        active|"")
            ;;
        *)
            log "powerd state is '$state_lc'; waking powerd"
            lipc-set-prop -i com.lab126.powerd powerButton 1 >/dev/null 2>&1
            usleep 400000
            ;;
    esac

    if pidof pillowd >/dev/null 2>&1; then
        log "Kindle UI already running"
        lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1
    else
        start_kindle_gui
    fi
}

cleanup_trap() {
    trap - EXIT INT TERM HUP
    log "cleanup trap fired; restoring Kindle UI"
    restore_kindle_ui
    release_lock
    exit 0
}

capture_test_diag() {
    label="${1:-test}"
    out="/mnt/us/weread-fullscreen-${label}.txt"
    shot="/mnt/us/weread-fullscreen-${label}.png"
    {
        echo "WeRead Fullscreen Test Diagnostics"
        date
        echo
        echo "== /proc/uptime =="
        cat /proc/uptime 2>&1
        echo
        echo "== xwininfo -root -tree =="
        xwininfo -root -tree 2>&1
        echo
        echo "== appmgrd activeApp =="
        lipc-get-prop com.lab126.appmgrd activeApp 2>&1
        echo
        echo "== powerd state =="
        lipc-get-prop com.lab126.powerd state 2>&1
        echo
        echo "== cssInjections patched? =="
        if is_css_patched "$CSSINJECT_FILE"; then
            echo "yes"
        else
            echo "no"
        fi
        echo
        echo "== log tail =="
        tail -n 30 "$LOG_FILE" 2>&1
    } > "$out" 2>&1

    if [ -x /usr/sbin/screenshot ]; then
        /usr/sbin/screenshot -f "$shot" >/dev/null 2>&1
    elif command -v screenshot >/dev/null 2>&1; then
        screenshot -f "$shot" >/dev/null 2>&1
    fi
    log "test diagnostics saved to $out and $shot"
}

try_start_browser() {
    start_arg="$1"
    log "starting appmgrd: $start_arg"
    lipc-set-prop com.lab126.appmgrd start "$start_arg" >/dev/null 2>&1
    i=0
    while [ "$i" -lt 30 ]; do
        browser_alive && return 0
        usleep 500000
        i=$((i + 1))
    done
    return 1
}

wait_for_exit() {
    auto_exit_seconds="${1:-0}"
    capture_after="${2:-0}"
    capture_label="${3:-test}"

    rm -f "$EVT_LOG" "$EVT_EVENT_LOG" "$EXIT_FLAG"
    rm -rf "$HOST_EXIT_FLAG" "$HOST_EXIT_FLAG_ALT"

    lipc-set-prop com.lab126.powerd preventScreenSaver 1 >/dev/null 2>&1

    power_devs="$(get_power_devices)"
    [ -n "$power_devs" ] || power_devs="/dev/input/event0 /dev/input/event1"
    log "exit listeners armed: evdev=[$(printf '%s ' $power_devs)] lipc=goingToScreenSaver host_flag=$HOST_EXIT_FLAG"

    # Match ONLY real press events ("code 116 ... value 1"), never evtest's
    # startup capability dump ("Event code 116 (Power)").
    evt_wrappers=""
    for power_dev in $power_devs; do
        [ -e "$power_dev" ] || continue
        devname="${power_dev##*/}"
        (
            script -f /dev/null -c "evtest $power_dev" 2>&1 |
            while IFS= read -r line; do
                printf '%s [%s] %s\n' "$(date '+%H:%M:%S')" "$devname" "$line" >> "$EVT_LOG"
                case "$line" in
                    *"code 116 "*"value 1"*)
                        log "power key press detected on $devname"
                        : > "$EXIT_FLAG"
                        ;;
                esac
            done
        ) &
        evt_wrappers="$evt_wrappers $!"
    done

    lipc-wait-event com.lab126.powerd goingToScreenSaver > "$EVT_EVENT_LOG" 2>&1 &
    waiter_pid=$!

    # Periodically reset idle timer so long reading sessions stay awake.
    (
        while :; do
            sleep 240
            lipc-set-prop -i com.lab126.powerd touchScreenSaverTimeout 1 >/dev/null 2>&1
        done
    ) &
    keepalive_pid=$!

    now="$(date +%s)"
    deadline=0
    if [ "$auto_exit_seconds" -gt 0 ] 2>/dev/null; then
        deadline=$((now + auto_exit_seconds))
    fi
    capture_due=0
    if [ "$capture_after" -gt 0 ] 2>/dev/null; then
        capture_due=$((now + capture_after))
    fi

    reason=""
    while :; do
        if [ -e "$EXIT_FLAG" ] || grep -q "code 116 .*value 1" "$EVT_LOG" 2>/dev/null; then
            reason="power-button"
            break
        fi
        if [ -e "$HOST_EXIT_FLAG" ] || [ -e "$HOST_EXIT_FLAG_ALT" ]; then
            reason="usb-exit-flag"
            break
        fi
        if grep -q "goingToScreenSaver" "$EVT_EVENT_LOG" 2>/dev/null; then
            reason="powerd-screensaver"
            break
        fi
        if [ -n "$waiter_pid" ] && ! kill -0 "$waiter_pid" 2>/dev/null; then
            waiter_pid=""
        fi
        if ! browser_alive; then
            reason="browser-closed"
            break
        fi
        if [ "$capture_due" -gt 0 ] && [ "$(date +%s)" -ge "$capture_due" ]; then
            capture_test_diag "$capture_label"
            capture_due=0
        fi
        if [ "$deadline" -gt 0 ] && [ "$(date +%s)" -ge "$deadline" ]; then
            reason="auto-exit"
            break
        fi
        usleep 300000
    done

    log "exiting fullscreen, reason: $reason"
    rm -rf "$HOST_EXIT_FLAG" "$HOST_EXIT_FLAG_ALT"
    kill "$keepalive_pid" >/dev/null 2>&1
    [ -n "$waiter_pid" ] && kill "$waiter_pid" >/dev/null 2>&1
    killall evtest >/dev/null 2>&1
    for pid in $evt_wrappers; do
        kill "$pid" >/dev/null 2>&1
    done
    for pid in $evt_wrappers; do
        wait "$pid" 2>/dev/null
    done

    # Do NOT double-clear with eips -c here; lab126_gui paints a clean refresh
    # as it comes up (avoiding a black flash that looks like a reboot).
    restore_kindle_ui
}

launch_fullscreen() {
    # $1 = target URL (or "" to restore browser's last page)
    # $2 = 1 to enable WeRead full-height patch, 0 for pure mode
    # $3 = auto-exit seconds (0 = manual exit via power button)
    # $4 = capture screenshot/info after N seconds (0 = disabled)
    # $5 = diagnostic label (default "test")
    target_url="${1:-}"
    use_css_patch="${2:-1}"
    auto_exit_seconds="${3:-0}"
    capture_after="${4:-0}"
    capture_label="${5:-test}"

    if ! acquire_lock; then
        exit 0
    fi

    log "=== launch WeRead fullscreen (url='${target_url:-<last>}' patch=$use_css_patch auto_exit=$auto_exit_seconds) ==="

    rm -rf "$HOST_EXIT_FLAG" "$HOST_EXIT_FLAG_ALT"
    lipc-set-prop com.lab126.powerd preventScreenSaver 1 >/dev/null 2>&1
    killall evtest >/dev/null 2>&1

    if ! pidof pillowd >/dev/null 2>&1; then
        log "pillowd not running before launch; restoring first"
        restore_kindle_ui
        usleep 500000
    fi

    close_browser
    trap cleanup_trap EXIT INT TERM HUP

    if [ "$use_css_patch" = "1" ]; then
        if ! prepare_cssinject; then
            log "WARNING: continuing without WeRead layout patch"
        fi
    else
        restore_cssinject
    fi

    stop_kindle_gui
    refresh_screen
    eips 2 2 "Starting WeRead Fullscreen..." >/dev/null 2>&1
    eips 2 4 "Exit: short-press Power button once" >/dev/null 2>&1

    started=1
    if [ -n "$target_url" ]; then
        if try_start_browser "app://$HANDLER_ID?view=$target_url"; then
            started=0
            log "browser started with target URL"
        else
            log "view URL failed; retrying plain browser start"
        fi
    fi
    if [ "$started" -ne 0 ]; then
        if try_start_browser "app://$HANDLER_ID"; then
            started=0
            log "browser started (restoring last page)"
        fi
    fi

    if [ "$started" -ne 0 ]; then
        log "ERROR: browser failed to start; restoring Kindle UI"
        trap - EXIT INT TERM HUP
        restore_kindle_ui
        release_lock
        eips 2 2 "Failed to start browser. Check weread-fullscreen.log" >/dev/null 2>&1
        sleep 3
        return 1
    fi

    # Small grace period before arming exit listener
    usleep 500000
    wait_for_exit "$auto_exit_seconds" "$capture_after" "$capture_label"

    trap - EXIT INT TERM HUP
    release_lock
    log "=== WeRead fullscreen exited cleanly ==="
    return 0
}
