# Sourced by entrypoint.sh: a short system report before the start and, after a failed one, what to do. Both also go to
# /data/diagnosis.txt. It never prints the API key.
DATA=${STRATA_DATA:-/data}
REPORT=$DATA/diagnosis.txt
ENGINE_LOG=$DATA/state/strata/launch/${PRESET:-docker}.engine.log

# one line per engine: "name version [version...]"; two versions mean that one was downloaded next to the image's
engines() {
  c=${STRATA_COMPONENTS_DIR:-/opt/strata/components}
  for e in "$c"/engine "$c"/shapes/*/engine; do
    [ -d "$e" ] || continue
    n=${e%/engine}; n=${n##*/}; [ "$e" = "$c/engine" ] && n=main
    v=""; for x in "$e"/*/; do [ -d "$x" ] || continue; x=${x%/}; x=${x##*/}; v="$v ${x%%-*}"; done
    echo "$n$v"
  done
}

report() {
  echo "===== Strata diagnosis: start ====="
  echo "Image:    ${STRATA_IMAGE_VERSION:-unknown} (experimental, unofficial, use at your own risk)"
  echo "Profile:  ${STRATA_LEGACY_PROFILE:-none}"
  echo "Settings: model=${MODEL_CHOICE:-${FAMILY:-}/${MODEL:-}} context=${CONTEXT:-default} drafting=${DRAFTING:-default} pictures=${VISION:-default} parallel=${PARALLEL:-default} kv=${KV:-default}"
  flags=" $(grep -m1 '^flags' "${STRATA_CPUINFO:-/proc/cpuinfo}" 2>/dev/null) "
  cpu=""; for f in avx avx2 fma f16c; do case "$flags" in *" $f "*) cpu="$cpu $f=yes" ;; *) cpu="$cpu $f=no" ;; esac; done
  echo "CPU:     $cpu"
  echo "Engines:  $(engines | paste -sd ';' - | sed 's/;/; /g')"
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
cpu_missing() {
  # CPU flags the Glimmer CPU share needs; prints the missing ones (empty when all are there). STRATA_CPUINFO is a test hook.
  flags=" $(grep -m1 '^flags' "${STRATA_CPUINFO:-/proc/cpuinfo}" 2>/dev/null) "
  m=""; for f in avx2 fma f16c; do case "$flags" in *" $f "*) ;; *) m="$m $f" ;; esac; done
  printf '%s' "$m"
}

diagnose() {
  echo "===== Strata diagnosis: the start failed (code $1) ====="
  log=""; [ -n "$(find "$ENGINE_LOG" -newer "$MARK" 2>/dev/null)" ] && log=$ENGINE_LOG
  tail=""; [ -n "$log" ] && tail=$(tail -n 25 "$log")
  out=""; [ -s "${2:-}" ] && out=$(tail -n 25 "$2" | hide)
  all=$(printf '%s\n%s\n' "$out" "$tail")
  fits=$(printf '%s' "$all" | sed -n 's/.*(\([0-9][0-9]*\) tokens fit here).*/\1/p' | tail -n 1)
  if engines | awk 'NF>2{f=1} END{exit !f}'; then
    echo "Cause:    a downloaded engine replaced the one of the image and does not run on this hardware."
    echo "          Add the variable STRATA_UPDATE_FEED = /nonexistent and apply the container."
  elif [ -n "$fits" ]; then
    echo "Cause:    the context is too long for the video memory. Set Context to $fits or less."
  elif printf '%s' "$all" | grep -qiE 'not enough device memory|out of memory|no VRAM'; then
    echo "Cause:    not enough memory. Use a shorter Context, Drafting off, Pictures off, Parallel 1, or a smaller model."
    if [ -n "${2:-}" ] && [ -f "$2.vram_min" ]; then
      echo "          Lowest free video memory seen while the engine ran: $(cat "$2.vram_min" 2>/dev/null) MiB."
    fi
  elif [ "$1" = 132 ] || printf '%s' "$all" | grep -E 'Illegal instruction|SIGILL' | grep -qviE 'warning|warn|expected|would'; then
    echo "Cause:    the engine used a CPU instruction this processor does not have. Please report it with the log."
  elif [ "$1" = 137 ]; then
    echo "Cause:    the process was killed, usually because the RAM ran out."
  elif printf '%s' "$all" | grep -qi 'no space left'; then
    echo "Cause:    the disk is full. Free space in the data folder."
  else
    echo "Cause:    not recognised. The last lines below and above say more."
  fi
  echo "--- engines ---"; engines
  if [ -n "$out" ]; then echo "--- last lines of the start ---"; printf '%s\n' "$out"; fi
  if [ -n "$log" ]; then echo "--- last lines of $log ---"; printf '%s\n' "$tail" | hide; fi
  echo "Report saved in $REPORT"
  echo "======================================================"
}
