# Starts both engines of the image on an emulated CPU with AVX and no AVX2. An AVX2 instruction on the way
# ends in "illegal instruction" and fails the build. It covers program start only: no model, no GPU.
ARG IMAGE
FROM nvidia/cuda:12.9.2-devel-ubuntu24.04 AS cuda
FROM ${IMAGE}
COPY --from=cuda /usr/local/cuda/lib64/stubs/libcuda.so /stub/libcuda.so.1
RUN apt-get update && apt-get install -y --no-install-recommends qemu-user
RUN set -eu; n=0; \
    for d in /opt/strata/components/engine/*/ /opt/strata/components/shapes/q4_lite/engine/*/; do \
      for arg in --geometry --build-info; do \
        rc=0; LD_LIBRARY_PATH="$d:/stub" qemu-x86_64 -cpu IvyBridge "${d}strata" $arg || rc=$?; \
        echo "== ${d}strata $arg -> exit $rc"; [ "$rc" -lt 126 ] || exit 1; \
      done; n=$((n+1)); \
    done; \
    [ "$n" -eq 2 ] || { echo "expected 2 engines, found $n"; exit 1; }
