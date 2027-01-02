#!/bin/sh
# Unraid has one dropdown per variable: MODEL_CHOICE=family/size becomes the FAMILY and MODEL that upstream's entry point reads.
echo "[!] Experimental, unofficial Strata build for old hardware. Use at your own risk." >&2
. "$(dirname "$0")/profiles.sh"                            # first: a profile sets the fields read below
[ "${KV:-}" = default ] && unset KV                       # the dropdown needs a word for "leave it to the engine"
case "${MODEL_CHOICE:-}" in
  "" | custom) ;;                                  # FAMILY and MODEL as given
  auto) unset FAMILY MODEL ;;
  */*) export FAMILY="${MODEL_CHOICE%%/*}" MODEL="${MODEL_CHOICE#*/}" ;;
  *) echo "[X] MODEL_CHOICE=$MODEL_CHOICE is not family/size, auto or custom." >&2; exit 2 ;;
esac
UPSTREAM=${UPSTREAM_ENTRYPOINT:-/opt/strata/entrypoint.sh}
# Only the server start is watched; `docker run ... sh` or `strata ...` go straight through.
case "${1:-}" in run | serve) ;; *) exec "$UPSTREAM" "$@" ;; esac

# Upstream saves the launch under PRESET (default "docker") and refuses to reuse it for another model (issue #19).
# "docker" stays with the model that has it; any other model gets its own name. Upstream carries the API key over.
# shortcut: only FAMILY/MODEL are compared, so switching between own files (MODEL_PATH alone) still needs PRESET.
if [ -z "${PRESET:-}" ] && [ -n "${FAMILY:-}${MODEL:-}" ]; then
  py=/opt/strata/terminal/python/bin/python3; [ -f "$py" ] || py=python3
  # if the list cannot be read, this prints nothing and "docker" stays
  other=$("${STRATA_CLI:-/opt/strata/terminal/bin/strata}" launch --list-presets --output json 2>/dev/null | "$py" -c '
import json, os, sys
saved = next((p for p in json.load(sys.stdin)["presets"] if p["name"] == "docker"), None)
if saved:
    other = any(os.environ.get(k.upper()) and os.environ[k.upper()].lower() != str(saved.get(k)).lower() for k in ("family", "model"))
else:  # a start that never finished leaves a saved launch without a preset
    other = os.path.exists(sys.argv[1])
print("yes" if other else "")
' "${STRATA_DATA:-/data}/state/strata/launch/docker.json" 2>/dev/null)
  if [ -n "$other" ]; then
    # same spelling as upstream's file names, so that the engine log is found under this name
    PRESET=$(printf '%s' "${FAMILY:-}-${MODEL:-}" | tr 'A-Z' 'a-z' | tr -cs 'a-z0-9_' '-' | cut -c1-48 | sed 's/^[-_]*//; s/[-_]*$//')
    export PRESET
    echo "This model has its own saved settings: preset '$PRESET' (\"docker\" belongs to another one)."
  fi
fi

. "$(dirname "$0")/diagnose.sh"
MARK=$(mktemp)
report | tee "$REPORT" 2>/dev/null

# Watch the start in the background: the engine log can show that part of the model runs on the CPU (hybrid CPU+GPU
# FFN). On a CPU without AVX2/FMA/F16C that share uses the slow base path, so warn in the container log and keep the
# engine's line in diagnosis.txt. Also sample the free video memory: after the exit the memory is freed again, so a
# memory failure can only name the lowest value seen while the engine ran. On a first start the model is downloaded
# first (hours), so the loop waits up to 24 hours; video memory is sampled only while the engine log exists, and the
# loop ends when the server is serving or the process ends.
watch_start() {
  missing=$(cpu_missing)
  hybrid=""
  vram_min=""
  i=0
  while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 17280 ]; do
    if [ -f "$ENGINE_LOG" ]; then
      if [ -z "$hybrid" ]; then
        line=$(grep -m1 'hybrid CPU+GPU FFN active' "$ENGINE_LOG" 2>/dev/null || true)
        if [ -n "$line" ]; then
          printf 'Hybrid:  %s\n' "$line" >> "$REPORT" 2>/dev/null || true
          if [ -n "$missing" ]; then
            echo "[!] Part of the model runs on the CPU (hybrid CPU+GPU FFN) and this CPU lacks:$missing - the CPU share uses the slow base path, about 0.8 tokens/s on an 8 GB card. Use a card with more video memory or a smaller model." >&2
          fi
          hybrid=1
        fi
      fi
      free=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d ' \r' || true)
      case "$free" in
        ''|*[!0-9]*) ;;
        *) if [ -z "$vram_min" ] || [ "$free" -lt "$vram_min" ]; then
             vram_min=$free
             printf '%s\n' "$vram_min" > "$OUT.vram_min" 2>/dev/null || true
           fi ;;
      esac
    fi
    if grep -qE 'Serving on port|Strata is serving' "$OUT" 2>/dev/null; then break; fi
    sleep 5
    i=$((i + 1))
  done
}

stop=""
# the output goes on to the container log and into a file, so that the report can quote it
tmp=$(mktemp -d); OUT=$tmp/start.log; mkfifo "$tmp/pipe"
tee "$OUT" < "$tmp/pipe" &
tee_pid=$!
"$UPSTREAM" "$@" > "$tmp/pipe" 2>&1 &
pid=$!
watch_start &
watch_pid=$!
trap 'stop=1; kill -TERM "$pid" "$watch_pid" 2>/dev/null' TERM INT     # docker stop: upstream's script shuts the server down
wait "$pid"; rc=$?
while kill -0 "$pid" 2>/dev/null; do wait "$pid"; rc=$?; done  # wait returns early when the trap runs
kill "$watch_pid" 2>/dev/null || true
# let tee write the last lines; not "wait": a process upstream left behind may hold the pipe open
i=0; while kill -0 "$tee_pid" 2>/dev/null && [ "$i" -lt 20 ]; do sleep 0.1; i=$((i + 1)); done
[ -z "$stop" ] && [ "$rc" -ne 0 ] && diagnose "$rc" "$OUT" | tee -a "$REPORT" 2>/dev/null
exit "$rc"
