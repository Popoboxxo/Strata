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

. "$(dirname "$0")/diagnose.sh"
MARK=$(mktemp)
report | tee "$REPORT" 2>/dev/null

stop=""
"$UPSTREAM" "$@" &
pid=$!
trap 'stop=1; kill -TERM "$pid" 2>/dev/null' TERM INT     # docker stop: upstream's script shuts the server down
wait "$pid"; rc=$?
while kill -0 "$pid" 2>/dev/null; do wait "$pid"; rc=$?; done  # wait returns early when the trap runs
[ -z "$stop" ] && [ "$rc" -ne 0 ] && diagnose "$rc" | tee -a "$REPORT" 2>/dev/null
exit "$rc"
