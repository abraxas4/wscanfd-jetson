#!/bin/sh
# Build and install the wscanfd SocketCAN driver for the running kernel, and
# set it up to load and configure the adapter automatically at boot/plug-in.
#
#   sudo ./install.sh              build, install, enable autoload (interfaces unchanged now)
#   sudo ./install.sh --no-load    do not modprobe / configure now
#   sudo ./install.sh --up-now      also configure and bring up the wscanfd interfaces now
#
# Does not touch CAN interfaces of other drivers (e.g. a built-in mttcan can0).
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
KVER=$(uname -r)
KDIR=/lib/modules/$KVER/build
MODDIR=/lib/modules/$KVER/updates
LOAD_NOW=yes
UP_NOW=no
for a in "$@"; do
	case "$a" in
		--no-load) LOAD_NOW=no ;;
		--up-now) UP_NOW=yes ;;
		-h|--help) sed -n '2,9p' "$0"; exit 0 ;;
		*) echo "unknown option: $a" >&2; exit 2 ;;
	esac
done

if [ "$(id -u)" -ne 0 ]; then
	echo "Please run as root: sudo ./install.sh" >&2
	exit 1
fi

echo "== kernel: $KVER ($(uname -m))"

# 1. headers
if [ ! -e "$KDIR/Makefile" ]; then
	echo "Kernel headers for $KVER not found at $KDIR." >&2
	if [ -r /etc/nv_tegra_release ]; then
		echo "On Jetson install them with: sudo apt install nvidia-l4t-kernel-headers" >&2
	else
		echo "Install them with: sudo apt install linux-headers-$KVER" >&2
	fi
	exit 1
fi
if ! command -v make >/dev/null 2>&1; then
	echo "make not found. Install build tools: sudo apt install build-essential" >&2
	exit 1
fi

# 2. compiler: prefer the gcc major version the kernel was built with
KCC_MAJOR=""
if [ -r /proc/version ]; then
	# take the x.y.z version that follows the compiler name (Jetson: "gcc.br_real (Buildroot 2022.08) 11.3.0")
	KCC_MAJOR=$(grep -oE 'gcc[^,]*' /proc/version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | tail -n1 | cut -d. -f1)
fi
CC_ARG=""
if [ -n "$KCC_MAJOR" ] && command -v "gcc-$KCC_MAJOR" >/dev/null 2>&1; then
	CC_ARG="CC=gcc-$KCC_MAJOR"
elif ! command -v gcc >/dev/null 2>&1; then
	echo "gcc not found. Install build tools: sudo apt install build-essential" >&2
	exit 1
fi
echo "== compiler: ${CC_ARG:-CC=gcc (default)} (kernel built with gcc major '${KCC_MAJOR:-unknown}')"

# 3. build
make -C "$HERE/kernel" clean >/dev/null 2>&1 || true
# shellcheck disable=SC2086
make -C "$HERE/kernel" $CC_ARG
KO="$HERE/kernel/wscanfd.ko"
[ -f "$KO" ] || { echo "build failed: $KO not produced" >&2; exit 1; }
VM=$(modinfo -F vermagic "$KO" | awk '{print $1}')
if [ "$VM" != "$KVER" ]; then
	echo "vermagic mismatch: module '$VM' vs running kernel '$KVER'" >&2
	exit 1
fi
echo "== built $KO (vermagic $(modinfo -F vermagic "$KO"))"

# 4. install module + autoload
install -d "$MODDIR"
install -m 644 "$KO" "$MODDIR/wscanfd.ko"
depmod -a "$KVER"
printf '%s\n' '# Load the Waveshare USB-CAN-FD SocketCAN driver at boot' 'wscanfd' \
	> /etc/modules-load.d/wscanfd.conf
echo "== installed $MODDIR/wscanfd.ko and /etc/modules-load.d/wscanfd.conf"

# 5. interface configuration (driver-matched udev rule -> systemd unit)
install -d /usr/lib/wscanfd
install -m 755 "$HERE/scripts/wscanfd-up" /usr/lib/wscanfd/wscanfd-up
if [ -e /etc/default/wscanfd-up ]; then
	echo "== keeping existing /etc/default/wscanfd-up"
else
	install -m 644 "$HERE/config/wscanfd-up.conf" /etc/default/wscanfd-up
	echo "== installed /etc/default/wscanfd-up"
fi
install -m 644 "$HERE/systemd/wscanfd-up@.service" /etc/systemd/system/wscanfd-up@.service
install -m 644 "$HERE/udev/80-wscanfd-up.rules" /etc/udev/rules.d/80-wscanfd-up.rules
systemctl daemon-reload
udevadm control --reload
echo "== installed udev rule and systemd unit for wscanfd interfaces"

# 6. apply now
if [ "$LOAD_NOW" = yes ]; then
	modprobe can-dev || true
	if grep -q '^wscanfd ' /proc/modules; then
		echo "== wscanfd already loaded"
	else
		modprobe wscanfd
		echo "== loaded wscanfd"
	fi
	if [ "$UP_NOW" = yes ]; then
		sleep 1
		/usr/lib/wscanfd/wscanfd-up --all || echo "== warning: configuring interfaces failed (see: journalctl -t wscanfd-up)" >&2
	fi
fi

echo
echo "Done. Check with:"
echo "  ip -details -br link | grep can"
echo "  journalctl -t wscanfd-up -b"
