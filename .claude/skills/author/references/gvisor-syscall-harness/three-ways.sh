#!/usr/bin/env bash
# three-ways.sh RUNTIME_DIR STATIC_PROGRAM
# One boot of the image's test machine runs PROGRAM on Linux itself (NATIVE), in a sandbox with gVisor's own network
# (NETSTACK), and in a container without a network namespace of its own under --network=host (HOSTNET).
# Run it in the image: docker run --rm --network none -u 1000:1000 -v DIR:/out IMAGE bash /out/three-ways.sh ...
# RUNTIME_DIR comes from `gvisor-build-runtime DIR`. It takes about 30 seconds without KVM.
set -euo pipefail
runtime=$(realpath "${1:?provide a runtime directory}")
program=$(realpath "${2:?provide a static program}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/guest"/{proc,dev,sys,tmp} "$work/root"/{bin,dev,proc,sys,tmp} "$work/root/container/rootfs"
install -m 755 "$program" "$work/guest/program"
install -m 755 "$program" "$work/root/program"
mkfs.erofs "$work/root/guest.erofs" "$work/guest" >/dev/null
cp -r "$runtime/gvisor-bin" "$runtime/runsc" "$work/root/"
chmod 755 "$work/root/runsc" "$work/root/gvisor-bin" "$work/root/gvisor-bin/"*
install -m 755 "$(command -v busybox)" "$work/root/bin/busybox"
ln -s busybox "$work/root/bin/sh"
# A container without a network namespace of its own uses the network of the guest.
python3 - > "$work/root/container/config.json" <<'CONTAINER'
import json
import sys

capabilities = ["CAP_NET_ADMIN", "CAP_NET_RAW", "CAP_NET_BIND_SERVICE"]
json.dump({
    "ociVersion": "1.0.0",
    "process": {"user": {"uid": 0, "gid": 0}, "args": ["/program"], "env": ["PATH=/"], "cwd": "/",
                "capabilities": {name: capabilities for name in ("bounding", "effective", "permitted")}},
    "root": {"path": "rootfs"},
    "annotations": {"dev.gvisor.spec.rootfs.source": "/guest.erofs", "dev.gvisor.spec.rootfs.type": "erofs",
                    "dev.gvisor.spec.rootfs.overlay": "memory"},
    "mounts": [{"destination": "/proc", "type": "proc", "source": "proc"}],
    "linux": {"namespaces": [{"type": kind} for kind in ("pid", "ipc", "uts", "mount")]},
}, sys.stdout)
CONTAINER
cat > "$work/root/init" <<'GUEST_INIT'
#!/bin/sh
if [ "$0" = /init ]; then
    /bin/busybox mkdir /newroot
    /bin/busybox mount -t tmpfs tmpfs /newroot
    /bin/busybox cp -a /bin /dev /proc /sys /tmp /gvisor-bin /runsc /guest.erofs /container /program /newroot/
    /bin/busybox cp /init /newroot/start
    exec /bin/busybox switch_root /newroot /start
fi
/bin/busybox --install -s /bin
export PATH=/bin
mount -t devtmpfs dev /dev
mount -t proc proc /proc
mount -t sysfs sys /sys
mkdir -p /dev/pts
mount -t devpts devpts /dev/pts
mount -t tmpfs tmpfs /tmp
ifconfig lo up
echo NATIVE-BEGIN; uname -r; /program; echo NATIVE-END
echo NETSTACK-BEGIN; /runsc --ignore-cgroups --network=none do --erofs=/guest.erofs --cwd=/ /program; echo NETSTACK-END
echo HOSTNET-BEGIN; /runsc --ignore-cgroups --network=host run --bundle=/container host-network; echo HOSTNET-END
sync
poweroff -f
GUEST_INIT
chmod 755 "$work/root/init"
(cd "$work/root" && find . -print0 | cpio --null --create --format=newc --quiet | gzip -1) > "$work/initrd.gz"
timeout 180s qemu-system-x86_64 -M pc,accel=tcg -cpu max -m 1024 -smp 2 -nodefaults -display none -serial stdio -no-reboot \
    -kernel /opt/gvisor-tools/linux -initrd "$work/initrd.gz" -append 'console=ttyS0 rdinit=/init panic=-1 quiet' \
    | tr -d '\r' | tee "$work/console"
grep -q '^HOSTNET-END' "$work/console" || { echo 'The guest stopped before the last run.' >&2; exit 2; }
