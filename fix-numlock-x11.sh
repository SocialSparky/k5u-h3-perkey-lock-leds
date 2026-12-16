#!/usr/bin/env bash
set -euo pipefail

RESYNC_BIN="/usr/local/bin/resync-numlock-led.sh"
WATCH_BIN="/usr/local/bin/numlock-sync-watch.sh"
SERVICE_NAME="numlock-dock-sync.service"
SERVICE_FILE="$HOME/.config/systemd/user/$SERVICE_NAME"
RULE_PREFIX="/etc/udev/rules.d/99-ignore-k5u-conflict"

usage() {
    cat <<'EOF'
Usage: ./fix-numlock-x11.sh [OPTION]

Options:
  (no option)       Install universal X11 Num Lock LED auto-resync service
  --detect-unbind   Also interactively detect a USB device and add a udev
                    unbind rule for its secondary keyboard interface
  --uninstall       Remove the systemd user service, scripts, and any udev
                    rules created by this installer
  -h, --help        Show this help message
EOF
}

if [ "$(id -u)" -eq 0 ]; then
    echo "Error: Run this script as your normal desktop user, not with sudo."
    echo "It will prompt for sudo only when writing system files."
    exit 1
fi

MODE="install"
case "${1:-}" in
    "")               MODE="install" ;;
    --detect-unbind)  MODE="detect" ;;
    --uninstall)      MODE="uninstall" ;;
    -h|--help)        usage; exit 0 ;;
    *)                echo "Unknown option: $1"; usage; exit 1 ;;
esac

uninstall_fix() {
    echo "Removing $SERVICE_NAME and helper scripts..."
    systemctl --user disable --now "$SERVICE_NAME" 2>/dev/null || true
    rm -f "$SERVICE_FILE"
    systemctl --user daemon-reload 2>/dev/null || true
    sudo rm -f "$WATCH_BIN" "$RESYNC_BIN"
    sudo rm -f "${RULE_PREFIX}-"*.rules
    sudo udevadm control --reload-rules
    echo "Done. (Any manually created rules under /etc/udev/rules.d/ were left untouched.)"
}

check_deps() {
    if [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
        echo "Error: Detected a Wayland session. This workaround targets X11 (libX11) only."
        exit 1
    fi

    for cmd in udevadm flock python3 systemctl sudo pgrep stdbuf timeout; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo "Error: Required command '$cmd' not found."
            exit 1
        fi
    done

    if ! python3 -c 'import ctypes; ctypes.cdll.LoadLibrary("libX11.so.6")' 2>/dev/null; then
        echo "Error: libX11.so.6 could not be loaded."
        exit 1
    fi
}

install_core() {
    echo "Installing $RESYNC_BIN..."
    sudo tee "$RESYNC_BIN" >/dev/null <<'EOF'
#!/usr/bin/env bash

DROP_DETECTED=0
for _ in $(seq 1 25); do
    if grep -qx "0" /sys/class/leds/*numlock*/brightness 2>/dev/null; then
        DROP_DETECTED=1
        break
    fi
    sleep 0.05
done

if [ "$DROP_DETECTED" -eq 0 ]; then
    exit 0
fi

sleep 0.05

DISP="${DISPLAY:-}"
XAUTH="${XAUTHORITY:-}"

if [ -z "$DISP" ] || [ -z "$XAUTH" ]; then
    SESSION_PID=$(pgrep -u "$USER" -n -f "cinnamon-session|mate-session|xfce4-session|gnome-session|lxsession|i3|openbox|csd-keyboard" || true)
    if [ -n "$SESSION_PID" ] && [ -r "/proc/$SESSION_PID/environ" ]; then
        [ -z "$DISP" ] && DISP=$(tr '\0' '\n' < "/proc/$SESSION_PID/environ" | sed -n 's/^DISPLAY=//p' | head -n1)
        [ -z "$XAUTH" ] && XAUTH=$(tr '\0' '\n' < "/proc/$SESSION_PID/environ" | sed -n 's/^XAUTHORITY=//p' | head -n1)
    fi
fi

DISP="${DISP:-:0}"
XAUTH="${XAUTH:-$HOME/.Xauthority}"

DISPLAY="$DISP" XAUTHORITY="$XAUTH" python3 -c '
import ctypes
x11 = ctypes.cdll.LoadLibrary("libX11.so.6")
x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
x11.XOpenDisplay.restype = ctypes.c_void_p
x11.XkbKeysymToModifiers.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x11.XkbKeysymToModifiers.restype = ctypes.c_uint
x11.XkbGetIndicatorState.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.POINTER(ctypes.c_uint)]
x11.XkbLockModifiers.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_uint, ctypes.c_uint]
dpy = x11.XOpenDisplay(None)
if dpy:
    mask = x11.XkbKeysymToModifiers(dpy, 0xff7f)
    state = ctypes.c_uint()
    x11.XkbGetIndicatorState(dpy, 0x0100, ctypes.byref(state))
    if state.value & 0x02:
        x11.XkbLockModifiers(dpy, 0x0100, mask, 0)
        x11.XFlush(dpy)
        x11.XkbLockModifiers(dpy, 0x0100, mask, mask)
        x11.XFlush(dpy)
    x11.XCloseDisplay(dpy)
'
EOF
    sudo chmod 755 "$RESYNC_BIN"

    echo "Installing $WATCH_BIN..."
    sudo tee "$WATCH_BIN" >/dev/null <<'EOF'
#!/usr/bin/env bash

LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/resync-numlock.lock"
action=""
is_kbd=0

stdbuf -oL udevadm monitor --udev --subsystem-match=input --property | while IFS= read -r line; do
    if [ -z "$line" ]; then
        if [ "$action" = "add" ] && [ "$is_kbd" -eq 1 ]; then
            flock -n "$LOCK_FILE" /usr/local/bin/resync-numlock-led.sh &
        fi
        action=""
        is_kbd=0
        continue
    fi
    case "$line" in
        ACTION=*) action="${line#ACTION=}" ;;
        ID_INPUT_KEYBOARD=1) is_kbd=1 ;;
    esac
done
EOF
    sudo chmod 755 "$WATCH_BIN"

    echo "Installing $SERVICE_FILE..."
    mkdir -p "$HOME/.config/systemd/user"
    cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Re-sync X11 Num Lock LED on USB keyboard hotplug
After=graphical-session.target

[Service]
Type=simple
ExecStart=$WATCH_BIN
Restart=always
RestartSec=2

[Install]
WantedBy=default.target
EOF

    systemctl --user daemon-reload
    systemctl --user enable --now "$SERVICE_NAME"
    echo "Universal Num Lock re-sync service is installed and running."
}

detect_and_unbind() {
    echo ""
    echo "=== Interactive USB Conflict Detection ==="
    echo "1. Disconnect/undock ONLY the problem peripheral (e.g., lift your mouse off its dock)."
    read -r -p "Press Enter when disconnected, then reconnect it within 30 seconds... " _

    echo "Listening for the newly attached keyboard sub-interface..."
    local action="" is_kbd=0 devpath=""
    local found_vid="" found_pid="" found_ifnum="" found_prod="" found_bnum=""

    while IFS= read -r line; do
        if [ -z "$line" ]; then
            if [ "$action" = "add" ] && [ "$is_kbd" -eq 1 ] && [ -n "$devpath" ]; then
                local dir="/sys${devpath}"
                while [ "$dir" != "/sys" ] && [ "$dir" != "/" ]; do
                    local parent
                    parent=$(dirname "$dir")
                    if [ -f "$dir/bInterfaceNumber" ] && [ -f "$parent/idVendor" ] && [ -f "$parent/idProduct" ]; then
                        found_vid=$(cat "$parent/idVendor" 2>/dev/null || true)
                        found_pid=$(cat "$parent/idProduct" 2>/dev/null || true)
                        found_ifnum=$(cat "$dir/bInterfaceNumber" 2>/dev/null || true)
                        found_bnum=$(cat "$parent/bNumInterfaces" 2>/dev/null || echo "?")
                        found_prod=$(cat "$parent/product" 2>/dev/null || echo "Unknown USB device")
                        break
                    fi
                    dir="$parent"
                done
                if [ -n "$found_vid" ] && [ -n "$found_pid" ] && [ -n "$found_ifnum" ]; then
                    break
                fi
            fi
            action=""
            is_kbd=0
            devpath=""
            continue
        fi
        case "$line" in
            ACTION=*) action="${line#ACTION=}" ;;
            ID_INPUT_KEYBOARD=1) is_kbd=1 ;;
            DEVPATH=*) devpath="${line#DEVPATH=}" ;;
        esac
    done < <(timeout 30 stdbuf -oL udevadm monitor --udev --subsystem-match=input --property)

    if [ -z "$found_vid" ]; then
        echo "No USB keyboard interface hotplug event detected within 30 seconds."
        echo "The universal re-sync service is still active and requires no further changes."
        return
    fi

    echo ""
    echo "Detected candidate:"
    echo "  Product:          $found_prod"
    echo "  VID:PID:          ${found_vid}:${found_pid}"
    echo "  Interface number: $found_ifnum (total interfaces: $found_bnum)"

    if [ "$found_vid" = "3434" ]; then
        echo "Aborting udev unbind: VID 3434 is Keychron. Do not unbind your keyboard."
        return
    fi

    if [ "$found_bnum" = "1" ]; then
        echo "Aborting udev unbind: This device has only 1 interface (likely a real keyboard)."
        return
    fi

    read -r -p "Create a udev rule to unbind usbhid from interface $found_ifnum of ${found_vid}:${found_pid}? [y/N] " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        echo "Skipped udev unbind rule. The universal re-sync service remains active."
        return
    fi

    local rule_file="${RULE_PREFIX}-${found_vid}-${found_pid}-if${found_ifnum}.rules"
    sudo tee "$rule_file" >/dev/null <<EOF
ACTION=="bind", SUBSYSTEM=="usb", DRIVER=="usbhid", ATTRS{idVendor}=="$found_vid", ATTRS{idProduct}=="$found_pid", ATTR{bInterfaceNumber}=="$found_ifnum", RUN+="/bin/sh -c 'echo -n %k > /sys/bus/usb/drivers/usbhid/unbind'"
EOF
    sudo udevadm control --reload-rules
    echo "Wrote $rule_file and reloaded udev rules."
}

case "$MODE" in
    uninstall)
        uninstall_fix
        ;;
    install)
        check_deps
        install_core
        ;;
    detect)
        check_deps
        install_core
        detect_and_unbind
        ;;
esac