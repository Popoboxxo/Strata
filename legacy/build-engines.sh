#!/bin/sh
# Runs INSIDE nvidia/cuda:12.9.2-devel-ubuntu24.04. Builds the engine packages for older hardware with upstream's
# own packaging scripts, unchanged: NVIDIA cards from Pascal (sm_61) up and x86-64 CPUs with AVX but no AVX2/FMA.
#   build-engines.sh <upstream source tree> <output folder>
set -eu
src=$(CDPATH= cd -- "$1" && pwd -P)
out=$2
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends build-essential ca-certificates git libgomp1 libatomic1 python3 python3-pip python3-venv unzip
python3 -m venv /venv
/venv/bin/pip install --no-cache-dir -r "$src/terminal/requirements.txt" -r "$src/terminal/requirements-build.txt"
export PATH=/venv/bin:$PATH PYTHON=/venv/bin/python3
git config --global --add safe.directory "$src"
# no GPU driver in a build container: the toolkit's stub lets the built program start for the script's --geometry check
cp /usr/local/cuda/lib64/stubs/libcuda.so /usr/lib/x86_64-linux-gnu/libcuda.so.1

# Upstream 0.2.47 calls __nanosleep in one NemoChonk barrier; sm_6x has no such instruction, there the loop just spins.
# Only this build copy is changed, and nothing changes for sm_70 and newer.
sed -i 's|while (\*vp < target) { __nanosleep(32); }|while (*vp < target) {\n#if __CUDA_ARCH__ >= 700\n            __nanosleep(32);\n#endif\n        }|' \
  "$src/engine/src/nemochonk/ncx/ncx_dsa_prefill.cuh"

# Upstream 0.2.47+ adds a dynamic AVX2 initializer: Mxfp4E8m0Lut in engine/src/quant/x86/dot_avx2.cpp (an AVX2 tier
# file). The table fill is vectorized with AVX2 and runs in a global constructor before main(), so an AVX-only CPU
# dies with SIGILL at start, before the runtime CPU check (issue #7, upstream #12986). Upstream PR #12918 makes both
# LUTs constexpr; its diff sits in legacy/patches and is applied to this build copy only. 0.2.46 has no such table
# and stays untouched; if upstream ships the fix itself, the constexpr table is detected and the patch is skipped.
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
lut_patch="$here/patches/avx2-static-initializer.patch"
if grep -q 'struct Mxfp4E8m0Lut' "$src/engine/src/quant/x86/dot_avx2.cpp"; then
  if grep -q 'constexpr Mxfp4E8m0Lut' "$src/engine/src/quant/x86/dot_avx2.cpp"; then
    echo "AVX2 LUT is already constexpr; patch not needed"
  else
    git -C "$src" apply --check "$lut_patch" \
      || { echo "AVX2 LUT patch does not apply (upstream changed the table?)" >&2; exit 1; }
    git -C "$src" apply "$lut_patch"
    grep -q 'constexpr Mxfp4E8m0Lut' "$src/engine/src/quant/x86/dot_avx2.cpp" \
      || { echo "AVX2 LUT patch left no constexpr table" >&2; exit 1; }
    echo "AVX2 LUT static initializer patched (upstream PR #12918)"
  fi
fi

# Glimmer's standalone build hardcodes an SSE4.2 baseline for its CPU files and ignores the engine's ISA floor
# (upstream issue #13037). On a CPU without AVX2 that baseline is the only tier that runs, so the CPU share (pictures
# on the CPU, the CPU FFN share) stays scalar. Apply the 13-line CMake change from the issue to this build copy and
# pass the floor to the glimmer build below: the baseline files are then built for AVX (no AVX2 / FMA / F16C), like
# the main engine. If upstream ships the switch itself, it is detected and the patch is skipped.
glimmer_cmake="$src/engine/src/glimmer/CMakeLists.txt"
glimmer_patch="$here/patches/glimmer-avx-floor.patch"
if grep -q 'STRATA_ISA_FLOOR' "$glimmer_cmake"; then
  echo "glimmer already takes STRATA_ISA_FLOOR from upstream; patch not needed"
else
  git -C "$src" apply --check "$glimmer_patch" \
    || { echo "glimmer AVX floor patch does not apply (upstream changed CMakeLists.txt?)" >&2; exit 1; }
  git -C "$src" apply "$glimmer_patch"
  grep -q 'STRATA_ISA_FLOOR STREQUAL "avx"' "$glimmer_cmake" \
    || { echo "glimmer AVX floor patch left no floor check" >&2; exit 1; }
  echo "glimmer AVX floor patch applied (upstream issue #13037)"
fi

# The release script says STRATA_PORTABLE=ON (AVX2). Its extra arguments come later on the cmake line, so these win.
# one image for every card: upstream's CUDA 12 list without sm_60 (P100)
archs="61;70;75;80;86;89;120"
# BUILD_VISION=0 stays the exported default for every child build; the main engine build overrides it to 1 below.
export VARIANT=cuda12 ARCHS="$archs" BUILD_VISION=0 STRATA_KEEP_SYMBOLS=0
# The picture reader (strata-vision) is its own cmake project: the upstream script configures it with
# STRATA_PORTABLE=ON (AVX2 floor) and passes no extra flags. Patch that one line in this build copy to the same AVX
# floor as the engine. The reader's CPU kernels are runtime-dispatched tiers (SSE4.1/AVX/AVX2/AVX-512); the floor only
# lowers the generic code. It is one binary for CPU and GPU: started without --gpu it encodes on the CPU and opens no
# CUDA context, so VISION=cpu works on a card too small for GPU encoding.
sed -i 's|-DSTRATA_VISION_CUDA=ON -DSTRATA_PORTABLE=ON|-DSTRATA_VISION_CUDA=ON -DSTRATA_PORTABLE=OFF -DSTRATA_ISA_FLOOR=avx|' \
  "$src/tools/packaging/build_cuda_linux.sh"
grep -q 'STRATA_ISA_FLOOR=avx' "$src/tools/packaging/build_cuda_linux.sh" \
  || { echo "vision floor patch did not apply to build_cuda_linux.sh (upstream line changed?)" >&2; exit 1; }
# The RPATH flags: the packager refuses a program that looks for libraries in a folder of the build machine.
export STRATA_CMAKE_EXTRA="-DSTRATA_PORTABLE=OFF -DSTRATA_ISA_FLOOR=avx -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_SKIP_BUILD_RPATH=OFF -DCMAKE_INSTALL_RPATH=\$ORIGIN"

# The picture reader (strata-vision) goes into the two packages whose models read pictures with it: the main engine
# (Ornith, Qwen3.6, Qwen3.8-Flash-Next) and the q4_lite shape (Qwen4-35B-A3B). Upstream's own q4_lite package carries
# strata-vision too (fetch-engines.py: "strata-q4-lite + strata + strata-vision"), and setup turns pictures off
# ("this engine component has no image encoder") when the q4_lite package has no reader. The other shapes (nemochonk,
# dsv41, glimmer) read pictures inside their own runner and need no strata-vision.
BUILD_VISION=1 BUILD=/tmp/build-main OUT="$out/engine" sh "$src/tools/packaging/build_cuda_linux.sh"
# Qwen4-35B-A3B runs on its own engine shape; with the reader beside its strata
BUILD_VISION=1 SHAPE=q4_lite BUILD=/tmp/build-q4 OUT="$out/q4_lite" sh "$src/tools/packaging/build_cuda_linux.sh"

# the floor must really be in both builds (a later upstream change could override it)
for b in /tmp/build-main /tmp/build-q4; do
  grep -q '^STRATA_ISA_FLOOR:.*=avx$' "$b/CMakeCache.txt" || { echo "STRATA_ISA_FLOOR=avx is not set in $b" >&2; exit 1; }
  grep -q '^STRATA_PORTABLE:.*=OFF$' "$b/CMakeCache.txt" || { echo "STRATA_PORTABLE is not OFF in $b" >&2; exit 1; }
done
# the reader's separate cmake project must carry the AVX floor too (its build dir is inside the upstream tree)
vb="$src/build-vision-cuda12/CMakeCache.txt"
grep -q '^STRATA_ISA_FLOOR:.*=avx$' "$vb" || { echo "STRATA_ISA_FLOOR=avx is not set in the vision build ($vb)" >&2; exit 1; }
grep -q '^STRATA_PORTABLE:.*=OFF$' "$vb" || { echo "STRATA_PORTABLE is not OFF in the vision build ($vb)" >&2; exit 1; }

# The families with their own engine that have code for Pascal. Ling-3.2-Air needs AVX2; Inkling needs sm_70 and is
# not built yet.
cd "$src"
for s in nemochonk dsv41; do
  python3 "tools/packaging/$s/build.py" --backend cuda --variant cuda12 --cuda-archs="$archs" \
    --extra-cmake=-DSTRATA_EXPERIMENTAL_SM60=ON --build-dir "/tmp/build-$s" --out "$out/$s" ${JOBS:+--jobs "$JOBS"}
done

# Muse-Glimmer has no code for Pascal: its engine starts at sm_70. Its CPU kernels choose AVX2 or - when the patch above
# applied - the AVX baseline at run time (STRATA_ISA_FLOOR=avx), so an AVX-only CPU is not stuck on SSE4.2.
python3 tools/packaging/glimmer/build.py --backend cuda --variant cuda12 --cuda-archs="70;75;80;86;89;120" \
  --extra-cmake=-DSTRATA_ISA_FLOOR=avx \
  --build-dir /tmp/build-glimmer --out "$out/glimmer" ${JOBS:+--jobs "$JOBS"}
