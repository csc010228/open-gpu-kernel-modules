#!/bin/bash
set -euo pipefail

driver_root=/run/nvidia/driver
if ! mountpoint -q /run/nvidia || [[ $(findmnt -no PROPAGATION /run/nvidia) != *shared* ]]; then
  echo "请用 /run/nvidia:/run/nvidia:shared 启动驱动容器" >&2
  exit 1
fi
mkdir -p "$driver_root"
if mountpoint -q "$driver_root"; then
  echo "$driver_root 已挂载，请检查是否有其他驱动容器或残留挂载" >&2
  exit 1
fi

# 安装宿主机内核头文件，用内核 BTF 作为基准编译驱动。
kver=$(uname -r)
build=/lib/modules/$kver/build
apt-get update
apt-get install -y --no-install-recommends "linux-headers-$kver"
[[ -e "$build/vmlinux" ]] || ln -s /sys/kernel/btf/vmlinux "$build/vmlinux"
make modules -j"$(nproc)" SYSSRC="$build" CC=gcc-12
cd kernel-open

# pahole.sh 可能忽略编码错误，替换旧驱动前先检查模块的 BTF 段。
for ko in nvidia*.ko; do
  if ! objdump -h "$ko" | awk '$2 == ".BTF" && $3 ~ /[1-9a-f]/ { found=1 } END { exit !found }'; then
    echo "$ko 缺少有效的 .BTF 段" >&2
    exit 1
  fi
done

# 旧驱动仍被占用时停止替换，避免继续卸载其他模块。
for mod in nvidia_drm nvidia_uvm nvidia_peermem nvidia_modeset nvidia nouveau; do
  [[ -d /sys/module/$mod ]] || continue
  if ! rmmod "$mod"; then
    echo "无法卸载 $mod，请释放宿主机上的 GPU 占用后重试" >&2
    if [[ $mod == nvidia_drm ]]; then
      for card in /sys/class/drm/card[0-9]*; do
        [[ -e "$card/dev" && "$card/device/driver" -ef /sys/bus/pci/drivers/nvidia ]] || continue
        nsenter -t 1 -m -- cat "/sys/kernel/debug/dri/${card##*card}/clients" >&2 || true
      done
    fi
    exit 1
  fi
done

# 通过宿主机 PID 让内核读取容器内的 GSP 固件，退出时恢复原路径。
fw_path=/sys/module/firmware_class/parameters/path
previous_fw_path=$(cat "$fw_path")
loaded=()
mounted=()
cleanup() {
  for target in "${mounted[@]}"; do umount "$target" || true; done
  # 只逆序卸载本次成功加载的模块。
  for mod in "${loaded[@]}"; do rmmod "$mod" || true; done
  echo "$previous_fw_path" > "$fw_path"
}
trap cleanup EXIT
trap 'exit 0' TERM INT
echo "/proc/$$/root/lib/firmware" > "$fw_path"

# 用宿主机的 modprobe 加载外部依赖，再加载新模块并检查内核注册的 BTF。
load_module() {
  local mod=$1 dep
  shift
  for dep in $(modinfo -F depends "$mod.ko" | tr ',' ' '); do
    [[ $dep == nvidia* ]] || nsenter -t 1 -m -- modprobe "$dep"
  done
  insmod "$mod.ko" "$@"
  loaded=("${mod//-/_}" "${loaded[@]}")
  [[ -s "/sys/kernel/btf/${mod//-/_}" ]] || { echo "内核未注册 $mod 的 BTF" >&2; exit 1; }
}
load_module nvidia
load_module nvidia-modeset
load_module nvidia-uvm
load_module nvidia-drm modeset=1

# 创建设备节点，保持容器运行直到收到停止信号。
nvidia-modprobe -c0 -u || true

# 通过 shared 卷向宿主机导出 Toolkit 的驱动根目录，避免递归挂载 /run/nvidia。
for source in / /proc /sys /dev; do
  target="$driver_root${source%/}"
  mount --bind "$source" "$target"
  mounted=("$target" "${mounted[@]}")
done

sleep infinity &
wait $!
