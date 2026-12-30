# Sourced by entrypoint.sh: a short system report before the start and, after a failed one, what to do. Both also go to
# /data/diagnosis.txt. It never prints the API key.
DATA=${STRATA_DATA:-/data}
REPORT=$DATA/diagnosis.txt
ENGINE_LOG=$DATA/state/strata/launch/${PRESET:-docker}.engine.log

report() {
  echo "===== Strata diagnosis: start ====="
  echo "Image:    ${STRATA_IMAGE_VERSION:-unknown} (experimental, unofficial, use at your own risk)"
  echo "Profile:  ${STRATA_LEGACY_PROFILE:-none}"
  echo "Settings: model=${MODEL_CHOICE:-${FAMILY:-}/${MODEL:-}} context=${CONTEXT:-default} drafting=${DRAFTING:-default} pictures=${VISION:-default} parallel=${PARALLEL:-default} kv=${KV:-default}"
  flags=" $(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null) "
  cpu=""; for f in avx avx2 fma f16c; do case "$flags" in *" $f "*) cpu="$cpu $f=yes" ;; *) cpu="$cpu $f=no" ;; esac; done
  echo "CPU:     $cpu"
  echo "RAM:      $(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%.0f GiB, %.0f GiB available", t/1048576, a/1048576}' /proc/meminfo)"
  gpu=$(nvidia-smi --query-gpu=name,driver_version,memory.total,memory.free --format=csv,noheader 2>/dev/null) || gpu=""
  echo "GPU:      ${gpu:-NOT VISIBLE: check the GPU UUID field and that the Nvidia Driver plugin is installed}"
  echo "Disk:     $(df -Ph "$DATA" 2>/dev/null | awk 'NR==2{print $4" free of "$2}') in $DATA"
  echo "Note:     warnings about missing AVX2 are expected, this image is built for AVX. 'result=11' lines come from NVIDIA's container toolkit."
  echo "==================================="
}

# the key must not end up in the report
hide() { awk '{ k = ENVIRON["API_KEY"]; while (k != "" && (i = index($0, k))) $0 = substr($0, 1, i-1) "***" substr($0, i+length(k)); print }' |
  sed -E '/[Kk][Ee][Yy]/ s/[A-Za-z0-9_-]{24,}/***/g'; }

# $1: exit code, $2: file with the output of this start. Only an engine log written during this start counts, so an old error is not blamed again.
diagnose() {
  echo "===== Strata diagnosis: the start failed (code $1) ====="
  log=""; [ -n "$(find "$ENGINE_LOG" -newer "$MARK" 2>/dev/null)" ] && log=$ENGINE_LOG
  tail=""; [ -n "$log" ] && tail=$(tail -n 25 "$log")
  out=""; [ -s "${2:-}" ] && out=$(tail -n 25 "$2" | hide)
  all=$(printf '%s\n%s\n' "$out" "$tail")
  fits=$(printf '%s' "$all" | sed -n 's/.*(\([0-9][0-9]*\) tokens fit here).*/\1/p' | tail -n 1)
  if [ -n "$fits" ]; then
    echo "Cause:    the context is too long for the video memory. Set Context to $fits or less."
  elif printf '%s' "$all" | grep -qiE 'not enough device memory|out of memory|no VRAM'; then
    echo "Cause:    not enough memory. Use a shorter Context, Drafting off, Pictures off, Parallel 1, or a smaller model."
  elif [ "$1" = 132 ] || printf '%s' "$all" | grep -qi 'illegal instruction'; then
    echo "Cause:    the engine used a CPU instruction this processor does not have. Please report it with the log."
  elif [ "$1" = 137 ]; then
    echo "Cause:    the process was killed, usually because the RAM ran out."
  elif printf '%s' "$all" | grep -qi 'no space left'; then
    echo "Cause:    the disk is full. Free space in the data folder."
  else
    echo "Cause:    not recognised. The last lines below and above say more."
  fi
  if [ -n "$out" ]; then echo "--- last lines of the start ---"; printf '%s\n' "$out"; fi
  if [ -n "$log" ]; then echo "--- last lines of $log ---"; printf '%s\n' "$tail" | hide; fi
  echo "Report saved in $REPORT"
  echo "======================================================"
}
