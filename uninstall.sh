#!/bin/sh
# Remove everything installed by install.sh for the running kernel.
#   sudo ./uninstall.sh            remove files; unload the module if possible
#   sudo ./uninstall.sh --keep-loaded   leave the module loaded
set -eu

KVER=$(uname -r)
UNLOAD=yes
[ "${1:-}" = "--keep-loaded" ] && UNLOAD=no

if [ "$(id -u)" -ne 0 ]; then
	echo "Please run as root: sudo ./uninstall.sh" >&2
	exit 1
fi

rm -f /etc/udev/rules.d/80-wscanfd-up.rules
rm -f /etc/systemd/system/wscanfd-up@.service
rm -f /usr/lib/wscanfd/wscanfd-up
rmdir /usr/lib/wscanfd 2>/dev/null || true
rm -f /etc/modules-load.d/wscanfd.conf
rm -f "/lib/modules/$KVER/updates/wscanfd.ko"
# module installed for other kernels by earlier runs
for f in /lib/modules/*/updates/wscanfd.ko; do
	[ -e "$f" ] || continue
	rm -f "$f"
	depmod -a "$(echo "$f" | cut -d/ -f4)" || true
done
depmod -a "$KVER"
systemctl daemon-reload
udevadm control --reload

if [ -e /etc/default/wscanfd-up ]; then
	echo "Kept /etc/default/wscanfd-up (your bitrate settings). Remove it manually if not needed."
fi

if [ "$UNLOAD" = yes ] && grep -q '^wscanfd ' /proc/modules; then
	if modprobe -r wscanfd 2>/dev/null; then
		echo "Unloaded wscanfd"
	else
		echo "Could not unload wscanfd (interfaces may be in use). It will be gone after reboot."
	fi
fi
echo "Uninstalled. The adapter's CAN interfaces disappear once the module is unloaded or after reboot."
