#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
[[ $EUID -eq 0 && $# -ge 2 && $2 == /* ]] || exit 2
base=$2
cd /
label=com.edimax.ax88179.driver
plist=/Library/LaunchDaemons/$label.plist
binary=/Library/PrivilegedHelperTools/edimax_driver
log=/var/log/edimax_driver.log
pidfile=/var/run/edimax_driver.pid
for d in /Library /Library/LaunchDaemons /Library/PrivilegedHelperTools; do
    [[ -d $d && ! -L $d && $(stat -f %u "$d") == 0 ]] || exit 1
    mode=$(stat -f %Lp "$d")
    (( (8#$mode & 022) == 0 )) || exit 1
done
if [[ ${1:-} != --locked ]]; then
    action=$1
    exec lockf -t 0 /Library/PrivilegedHelperTools/.etherlink.lock /bin/bash "$0" --locked "$base" "$action"
fi
set -- "$3" "$base"
stage=$(mktemp -d /Library/PrivilegedHelperTools/.edimax-check.XXXXXX)
trap 'for f in "$stage/helper" "$stage/bin" "$stage/plist"; do if [ -f "$f" ]; then unlink "$f"; fi; done; rmdir "$stage"' EXIT
digest() { shasum -a 256 "$1" | awk '{print $1}'; }
expectbin=@BINARY@
expectplist=@PLIST@
cp "$base/remove-service" "$stage/helper"
[ "$(digest "$stage/helper")" = @HELPER@ ]
chmod 700 "$stage/helper"
remove_ax() {
    if [ -f "$binary" ]; then [ ! -L "$binary" ] && [ "$(digest "$binary")" = "$expectbin" ] || return 1; fi
    if [ -f "$plist" ]; then [ ! -L "$plist" ] && [ "$(digest "$plist")" = "$expectplist" ] || return 1; fi
    if launchctl print system/$label >/dev/null 2>&1; then launchctl bootout system/$label; fi
    for n in {1..20}; do if ! pgrep -x -u 0 edimax_driver >/dev/null; then break; fi; sleep 1; done
    if pgrep -x -u 0 edimax_driver >/dev/null; then echo "Still running"; return 1; fi
    if [ -f "$binary" ]; then "$binary" --cleanup-interfaces; fi
    "$stage/helper"
    for f in "$plist" "$binary" "$log"; do if [ -f "$f" ] && [ ! -L "$f" ]; then unlink "$f"; fi; done
    if [ -f "$pidfile" ] && [ ! -L "$pidfile" ] && grep -q ' EDIMAX2 .* 0 0$' "$pidfile"; then unlink "$pidfile"; fi
    echo 'Edimax service, network entry, and files removed'
}
case "$1" in
 remove) [ -f "$binary" ] && [ -f "$plist" ] || exit 1; remove_ax; exit 0;;
 install) ;;
 *) exit 2;;
esac
if systemextensionsctl list | grep -i 'com.asix.dext.usbdevice' | grep -q 'activated enabled'; then
    echo 'Deactivate the official ASIX extension first.' >&2; exit 1
fi
for f in "$binary" "$plist" "$log" "$pidfile"; do if [ -e "$f" ] || [ -L "$f" ]; then echo "Existing file $f"; exit 1; fi; done
if launchctl print system/$label >/dev/null 2>&1 || ifconfig -l | grep -Eq '(^| )feth[01]( |$)' || plutil -p /Library/Preferences/SystemConfiguration/preferences.plist | grep -Eq '"DeviceName" => "feth[01]"|AX88179 \(Edimax\)'; then echo "Conflicting service"; exit 1; fi
cp "$base/edimax_driver" "$stage/bin"
cp "$base/$label.plist" "$stage/plist"
[ "$(digest "$stage/bin")" = "$expectbin" ]
[ "$(digest "$stage/plist")" = "$expectplist" ]
codesign --verify --strict --all-architectures "$stage/bin"
plutil -lint "$stage/plist"
chown root:wheel "$stage/bin" "$stage/plist"
chmod 755 "$stage/bin"
chmod 644 "$stage/plist"
trap 'trap - ERR; remove_ax; exit 1' ERR
mv "$stage/bin" "$binary"
"$binary" --configure-network
mv "$stage/plist" "$plist"
touch "$log"; chmod 600 "$log"
launchctl bootstrap system "$plist"
sleep 3
launchctl print system/$label | grep -E 'state = running'
ifconfig feth0 | grep -E 'media:|status:|flags'
ifconfig feth1 | grep 'flags'
networksetup -listnetworkserviceorder | grep -F 'AX88179 (Edimax)'
trap - ERR
