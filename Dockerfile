# syntax=docker/dockerfile:1
# Ubuntu 22.04 (linux/amd64), pinned to an image digest.
FROM ubuntu:22.04@sha256:9040fa528ca1bf83869d9572c53fa2047335e980ac5606774b369d3363d97591 AS toolchain

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates curl wget xz-utils git build-essential gfortran cmake openmpi-bin libopenmpi-dev \
 && rm -rf /var/lib/apt/lists/*

# Official CUDA 12.8.1 redistributables. Only the compiler/runtime components
# that the OCCA CUDA backend and per-case JIT need; no NVIDIA driver.
RUN set -eu; \
    base=https://developer.download.nvidia.com/compute/cuda/redist; \
    dir="$(mktemp -d)"; \
    mkdir -p /opt/cuda; \
    fetch() { \
      curl -fsSL --retry 3 "$base/$1" -o "$dir/component.tar.xz"; \
      printf '%s  %s\n' "$2" "$dir/component.tar.xz" | sha256sum -c -; \
      tar -xJf "$dir/component.tar.xz" --strip-components=1 -C /opt/cuda; \
    }; \
    fetch cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.8.93-archive.tar.xz 9961b3484b6b71314063709a4f9529654f96782ad39e72bf1e00f070db8210d3; \
    fetch cuda_cudart/linux-x86_64/cuda_cudart-linux-x86_64-12.8.90-archive.tar.xz 8d566b5fe745c46842dc16945cf36686227536decd2302c372be86da37faca68; \
    fetch cuda_cccl/linux-x86_64/cuda_cccl-linux-x86_64-12.8.90-archive.tar.xz 0740e9e01e4f15e17c5ab8d68bba4f8ec0eb6b84edccba4ac45112d2d2174e4b; \
    rm -rf "$dir"; \
    ln -s lib /opt/cuda/lib64; \
    printf '/opt/cuda/lib\n' >/etc/ld.so.conf.d/nekrs-cuda.conf; \
    ldconfig; \
    /opt/cuda/bin/nvcc --version

ENV PATH="/opt/nekrs/bin:/opt/cuda/bin:${PATH}" \
    NEKRS_HOME=/opt/nekrs \
    OCCA_CUDA_COMPILER=/opt/cuda/bin/nvcc \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility

FROM toolchain AS builder
ARG BUILD_JOBS=2
# Link against the CUDA driver stub during the build only. The real driver is
# injected by NVIDIA Container Toolkit when the final image runs on a GPU host.
RUN ln -sfn libcuda.so /opt/cuda/lib/stubs/libcuda.so.1
RUN git clone --depth 1 --branch v26.0 https://github.com/Nek5000/nekRS.git /src/nekrs \
 && test "$(git -C /src/nekrs rev-parse HEAD)" = 96b3cf9e5bacede16568826c04a21bc0fe50dc7d

RUN CC=mpicc CXX=mpicxx FC=mpifort cmake -G 'Unix Makefiles' -S /src/nekrs -B /src/build \
      -DCMAKE_INSTALL_PREFIX=/opt/nekrs \
      -DCUDAToolkit_ROOT=/opt/cuda \
      -DCMAKE_CUDA_COMPILER=/opt/cuda/bin/nvcc \
      -DCMAKE_EXE_LINKER_FLAGS=-Wl,-rpath-link,/opt/cuda/lib/stubs \
      -DCMAKE_SHARED_LINKER_FLAGS=-Wl,-rpath-link,/opt/cuda/lib/stubs \
      -DBACKEND_DEFAULT=CUDA \
      -DOCCA_ENABLE_CUDA=ON \
      -DOCCA_ENABLE_HIP=OFF -DOCCA_ENABLE_DPCPP=OFF -DOCCA_ENABLE_OPENCL=OFF -DOCCA_ENABLE_METAL=OFF \
      -DENABLE_HYPRE_GPU=OFF -DNEKRS_GPU_MPI=OFF \
      -DENABLE_ADIOS=OFF -DNEKRS_BUILD_FLOAT=OFF \
      '-DNEKRS_C_FLAGS=-O3 -g' '-DNEKRS_CXX_FLAGS=-O3 -g' '-DNEKRS_Fortran_FLAGS=-O3 -g' \
      '-DOCCA_CXXFLAGS=-w -O3 -g -ffast-math' \
      '-DOCCA_CUDA_COMPILER_FLAGS=-w -O3 -lineinfo --use_fast_math -ccbin=/usr/bin/g++' \
 && { cmake --build /src/build --target install --parallel "$BUILD_JOBS" \
      || { find /src/build -name build.log -type f -print -exec tail -n 70 {} \; ; exit 1; }; } \
 && test -x /opt/nekrs/bin/nekrs \
 && test -f /opt/nekrs/examples/channel/channel.par \
 && readelf -d /opt/nekrs/occa/lib/libocca.so | grep -F '[libcuda.so.1]'

FROM toolchain AS final
COPY --from=builder /opt/nekrs /opt/nekrs
COPY --chmod=755 docker/smoke-cuda.sh /usr/local/bin/nekrs-cuda-smoke
RUN groupadd --gid 1000 nekrs \
 && useradd --uid 1000 --gid 1000 --create-home nekrs \
 && install -d -o nekrs -g nekrs /work
ENV HOME=/home/nekrs
WORKDIR /work
USER 1000:1000
CMD ["nekrs-cuda-smoke"]
