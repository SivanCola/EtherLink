#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
[[ $EUID != 0 ]] || { echo 'Run as your regular login user. The driver step will request sudo.' >&2; exit 1; }
action=${1:-install}
target="$HOME/Applications/EtherLink.app"
sourceApp="$PWD/out/EtherLink.app"
digest() { shasum -a 256 "$1" | awk '{print $1}'; }
validate() {
    codesign --verify --deep --strict "$1"
    local d="$1/Contents/Resources/Driver"
    [[ $(plutil -extract CFBundleIdentifier raw -o - "$1/Contents/Info.plist") == io.github.sivancola.EtherLink ]]
    for f in service.sh remove-service edimax_driver com.edimax.ax88179.driver.plist; do
        [[ -f "$d/$f" && ! -L "$d/$f" ]] || exit 1
    done
    bash -n "$d/service.sh"
    plutil -lint "$d/com.edimax.ax88179.driver.plist"
}
manage() {
    local d="$target/Contents/Resources/Driver"
    local hash
    hash=$(digest "$d/service.sh")
    sudo /bin/bash -eu -c '
        export PATH=/usr/bin:/bin:/usr/sbin:/sbin
        umask 077
        cd /
        if [[ ! -e /Library/PrivilegedHelperTools && ! -L /Library/PrivilegedHelperTools ]]; then
            mkdir -m 755 /Library/PrivilegedHelperTools
        fi
        [[ -d /Library/PrivilegedHelperTools && ! -L /Library/PrivilegedHelperTools ]]
        [[ $(stat -f %u /Library/PrivilegedHelperTools) == 0 ]]
        mode=$(stat -f %Lp /Library/PrivilegedHelperTools)
        (( (8#$mode & 022) == 0 ))
        file=$(mktemp /Library/PrivilegedHelperTools/.etherlink.XXXXXX)
        trap "unlink \"$file\"" EXIT
        cp "$1/service.sh" "$file"
        [[ $(shasum -a 256 "$file" | cut -d " " -f 1) == "$2" ]]
        /bin/bash "$file" "$3" "$1"
    ' etherlink "$d" "$hash" "$1"
}
case "$action" in
    --check)
        validate "$sourceApp"
        bash -n install.sh
        echo "Build validated. No installation changes."
        ;;
    install)
        if [[ -e "$target" || -L "$target" || -e /Library/PrivilegedHelperTools/edimax_driver || -e /Library/LaunchDaemons/com.edimax.ax88179.driver.plist ]]; then
            echo "Existing application or driver detected. See README before upgrading." >&2; exit 1
        fi
        if ioreg -p IOUSB | grep -E 'AX88179@.* matched, active' >/dev/null; then
            echo "Disconnect the AX88179 adapter before installation." >&2; exit 1
        fi
        if systemextensionsctl list | grep -i 'com.asix.dext.usbdevice' | grep 'activated enabled' >/dev/null; then
            echo "Deactivate the ASIX extension and restart before installation." >&2; exit 1
        fi
        bash build.sh
        validate "$sourceApp"
        mkdir -p "$HOME/Applications"
        ditto "$sourceApp" "$target"
        validate "$target"
        if ! manage install; then
            echo "Driver installation failed. The app was retained for recovery. See README." >&2
            exit 1
        fi
        open "$target"
        echo 'Reconnect your USB adapter, then verify the interface and run diagnostics.'
        ;;
    --remove-driver)
        validate "$target"
        if ioreg -p IOUSB | grep -E 'AX88179@.* matched, active' >/dev/null; then
            echo "Disconnect the AX88179 adapter before removal." >&2; exit 1
        fi
        manage remove
        echo 'Driver removed. Quit EtherLink and move its app to the Trash if no longer needed.'
        ;;
    *) echo 'Usage: bash install.sh [--check | --remove-driver]' >&2; exit 2 ;;
esac
