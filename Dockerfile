# Build context = root of your cloned NVIDIA/open-gpu-kernel-modules (branch/tag 580.x)
#   docker build -t my-nvidia-driver:580.196.11-ubuntu22.04 .
FROM docker.1panel.live/library/ubuntu:22.04

ARG DEBIAN_FRONTEND=noninteractive
# MUST exactly match NVIDIA_VERSION in version.mk of your checkout
ARG DRIVER_VERSION=580.196.11

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential gcc-12 make bc kmod pciutils curl ca-certificates \
        xz-utils libelf-dev pkg-config \
    && rm -rf /var/lib/apt/lists/*

# Matching proprietary userspace + GSP firmware (open modules require GSP firmware)
RUN curl -fSL -o /tmp/nv.run \
      https://download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run \
    && sh /tmp/nv.run --silent --no-kernel-modules --no-questions --no-drm \
    && mkdir -p /opt/nvidia-firmware \
    && sh /tmp/nv.run --extract-only --target /tmp/nv \
    && cp -r /tmp/nv/firmware/. /opt/nvidia-firmware/ \
    && rm -rf /tmp/nv /tmp/nv.run

# Your cloned kernel module source
COPY . /usr/src/open-gpu-kernel-modules

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENV DRIVER_VERSION=${DRIVER_VERSION}
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]