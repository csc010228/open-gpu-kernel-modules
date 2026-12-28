FROM docker.1panel.live/library/ubuntu:22.04

ARG DRIVER_VERSION=580.196.11

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential gcc-12 kmod pciutils curl ca-certificates \
        xz-utils libelf-dev pahole \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fSL -o /tmp/nv.run \
      https://download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run \
    && sh /tmp/nv.run --silent --no-kernel-modules --no-questions --no-drm \
    && rm /tmp/nv.run

WORKDIR /open-gpu-kernel-modules
COPY . .
ENTRYPOINT ["bash", "./entrypoint.sh"]
