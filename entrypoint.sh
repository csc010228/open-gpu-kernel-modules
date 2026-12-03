#!/bin/bash
# Compiles the open kernel modules against the HOST's running kernel, then loads them.
set -uo pipefail          # not -e: unload must never abort early

KVER=$(uname -r)
SRC=/usr/src/open-gpu-kernel-modules
KO=$SRC/kernel-open
DRIVER_VERSION="${DRIVER_VERSION:-unknown}"

echo ">> Host kernel: $KVER, driver: $DRIVER_VERSION"

apt-get update
apt-get install -y --no-install-recommends "linux-headers-$KVER"

# Firmware
mkdir -p "/lib/firmware/nvidia/$DRIVER_VERSION"
cp -r /opt/nvidia-firmware/. "/lib/firmware/nvidia/$DRIVER_VERSION/" 2>/dev/null || true
umount -R -l /run/nvidia/driver 2>/dev/null || true
mkdir -p /run/nvidia/driver
mount --make-runbindable /sys 2>/dev/null || true
mount --make-private /sys 2>/dev/null || true
mount --rbind / /run/nvidia/driver
echo -n /run/nvidia/driver/lib/firmware > /sys/module/firmware_class/parameters/path

echo ">> Compiling modules"
cd "$SRC"
make modules -j"$(nproc)" SYSSRC="/lib/modules/$KVER/build" CC=gcc-12

# ---------- unload ----------
unload() {
  echo ">> Unloading NVIDIA kernel modules"

  # The persistence daemon lives on the HOST; reach it via PID 1's namespaces.
  nsenter --target 1 --mount --pid -- pkill -x nvidia-persistenced 2>/dev/null || true

  # Unload top-of-chain first. If nvidia_drm fails, the ones below will fail too —
  # we still attempt all of them so the user sees the full picture.
  local mods=(nvidia_drm nvidia_uvm nvidia_peermem nvidia_modeset nvidia)
  local failed=() m

  for m in "${mods[@]}"; do
    lsmod | grep -q "^$m " || continue
    echo "   rmmod $m"
    rmmod "$m" 2>/dev/null || failed+=("$m")
  done

  # One short retry: a CUDA/persistenced client may just be releasing the GPU.
  if [ "${#failed[@]}" -gt 0 ]; then
    sleep 2
    local still=()
    for m in "${failed[@]}"; do
      rmmod "$m" 2>/dev/null || still+=("$m")
    done
    failed=("${still[@]}")
  fi

  if [ "${#failed[@]}" -gt 0 ]; then
    echo
    echo "!! Failed to unload: ${failed[*]}"
    echo "!! Please rmmod them manually, in this order:"
    for m in "${failed[@]}"; do
      echo "!!    sudo rmmod $m"
    done
    echo
  else
    echo ">> All NVIDIA modules unloaded"
  fi

  echo -n "" > /sys/module/firmware_class/parameters/path 2>/dev/null || true
  umount -R -l /run/nvidia/driver 2>/dev/null || true
}

# Best-effort clear of any pre-existing modules before loading
for m in nouveau nvidia_peermem nvidia_drm nvidia_uvm nvidia_modeset nvidia; do
  rmmod "$m" 2>/dev/null || true
done

# Resolve dependencies via the HOST's modprobe (insmod doesn't do this)
echo ">> Loading dependencies"
for ko in nvidia nvidia-modeset nvidia-uvm nvidia-drm; do
  for dep in $(modinfo -F depends "$KO/$ko.ko" | tr ',' ' '); do
    case "$dep" in nvidia*|"") continue ;; esac
    echo "   modprobe $dep (needed by $ko)"
    nsenter --target 1 --mount -- modprobe "$dep" || echo "   !! could not load $dep"
  done
done

echo ">> Loading modules"
insmod "$KO/nvidia.ko"
insmod "$KO/nvidia-modeset.ko"
insmod "$KO/nvidia-uvm.ko"
insmod "$KO/nvidia-drm.ko" modeset=1

nvidia-modprobe -c0 -u 2>/dev/null || true
nvidia-smi || true
echo ">> Driver loaded. Stop the container to unload."

trap 'unload; exit 0' TERM INT
sleep infinity &
wait $!