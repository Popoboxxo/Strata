# Starts every engine of the image on an emulated CPU with AVX and no AVX2. An AVX2 instruction on the way
# ends in "illegal instruction" and fails the build. It covers program start only: no model, no GPU.
ARG IMAGE
FROM nvidia/cuda:12.9.2-devel-ubuntu24.04 AS cuda
FROM ${IMAGE}
COPY --from=cuda /usr/local/cuda/lib64/stubs/libcuda.so /stub/libcuda.so.1
RUN apt-get update && apt-get install -y --no-install-recommends qemu-user
RUN set -eu; n=0; \
    for d in /opt/strata/components/engine/*/ /opt/strata/components/shapes/*/engine/*/; do \
      bin=$(sed -n 's/.*"entrypoint": *"\([^"]*\)".*/\1/p' "$d/engine-component.json"); \
      for arg in --version --build-info; do \
        rc=0; LD_LIBRARY_PATH="$d:/stub" qemu-x86_64 -cpu IvyBridge "$d$bin" $arg || rc=$?; \
        echo "== $d$bin $arg -> exit $rc"; [ "$rc" -lt 126 ] || exit 1; \
      done; n=$((n+1)); \
    done; \
    [ "$n" -eq 5 ] || { echo "expected 5 engines, found $n"; exit 1; }
# the family list of the main engine must work on the emulated CPU too: it builds the family registry, more start code
# than --version
RUN set -eu; n=0; \
    for d in /opt/strata/components/engine/*/; do \
      [ -f "$d/engine-component.json" ] || continue; \
      bin=$(sed -n 's/.*"entrypoint": *"\([^"]*\)".*/\1/p' "$d/engine-component.json"); \
      rc=0; out=$(LD_LIBRARY_PATH="$d:/stub" qemu-x86_64 -cpu IvyBridge "$d$bin" --families 2>&1) || rc=$?; \
      echo "== $d$bin --families -> exit $rc"; printf '%s\n' "$out" | head -5; \
      [ "$rc" -lt 126 ] || exit 1; \
      [ -n "$out" ] || { echo "no families listed"; exit 1; }; \
      n=$((n+1)); \
    done; \
    [ "$n" -eq 1 ] || { echo "expected one main engine for --families, found $n"; exit 1; }
# our own parts, as they sit in the built image: the commands, a profile, and the report after a failed start
RUN set -eu; command -v strata; STRATA_DATA=/tmp strata-clean; \
    STRATA_LEGACY_PROFILE=pascal-5gb-ornith UPSTREAM_ENTRYPOINT=env /opt/strata/unraid-entrypoint.sh | grep -qx MODEL=Q4_K_M; \
    mkdir -p /tmp/d; rc=0; STRATA_DATA=/tmp/d UPSTREAM_ENTRYPOINT=false /opt/strata/unraid-entrypoint.sh run > /tmp/out || rc=$?; \
    [ "$rc" -eq 1 ]; grep -q "the start failed" /tmp/out; test -s /tmp/d/diagnosis.txt
# the real preset list is understood: a saved launch without a preset gives another model its own name
RUN set -eu; mkdir -p /tmp/p/state/strata/launch; echo '{}' > /tmp/p/state/strata/launch/docker.json; \
    STRATA_DATA=/tmp/p MODEL_CHOICE=ornith/Q4_K_M UPSTREAM_ENTRYPOINT=true /opt/strata/unraid-entrypoint.sh run | grep -q "preset 'ornith-q4_k_m'"
# the picture reader must start on the same emulated Ivy Bridge CPU: an AVX2 instruction in it fails the build here.
# The main engine package and the q4_lite shape package (Qwen4) each carry one strata-vision; the other shape
# engines read pictures inside their own runner. --version returns before the mmproj check, so no model is needed.
RUN set -eu; v=0; \
    for r in /opt/strata/components/engine/*/strata-vision /opt/strata/components/shapes/q4_lite/engine/*/strata-vision; do \
      [ -f "$r" ] || continue; d=$(dirname "$r"); \
      rc=0; out=$(LD_LIBRARY_PATH="$d:/stub" qemu-x86_64 -cpu IvyBridge "$r" --version 2>&1) || rc=$?; \
      echo "== $r --version -> exit $rc: $out"; \
      [ "$rc" -lt 126 ] || exit 1; \
      printf '%s' "$out" | grep -q "strata-vision" || { echo "reader printed no version banner"; exit 1; }; \
      v=$((v+1)); \
    done; \
    [ "$v" -eq 2 ] || { echo "expected two strata-vision readers (main engine and q4_lite shape), found $v"; exit 1; }; \
    ls /opt/strata/components/shapes/q4_lite/engine/*/strata-vision >/dev/null || { echo "the q4_lite shape package has no strata-vision: Qwen4 pictures would stay off"; exit 1; }
RUN [ "$STRATA_UPDATE_FEED" = /nonexistent ]
