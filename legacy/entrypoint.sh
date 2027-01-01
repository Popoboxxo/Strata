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

stop=""
# the output goes on to the container log and into a file, so that the report can quote it
tmp=$(mktemp -d); OUT=$tmp/start.log; mkfifo "$tmp/pipe"
tee "$OUT" < "$tmp/pipe" &
tee_pid=$!
"$UPSTREAM" "$@" > "$tmp/pipe" 2>&1 &
pid=$!
trap 'stop=1; kill -TERM "$pid" 2>/dev/null' TERM INT     # docker stop: upstream's script shuts the server down
wait "$pid"; rc=$?
while kill -0 "$pid" 2>/dev/null; do wait "$pid"; rc=$?; done  # wait returns early when the trap runs
# let tee write the last lines; not "wait": a process upstream left behind may hold the pipe open
i=0; while kill -0 "$tee_pid" 2>/dev/null && [ "$i" -lt 20 ]; do sleep 0.1; i=$((i + 1)); done
[ -z "$stop" ] && [ "$rc" -ne 0 ] && diagnose "$rc" "$OUT" | tee -a "$REPORT" 2>/dev/null
exit "$rc"
