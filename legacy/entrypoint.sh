#!/bin/sh
# Unraid has one dropdown per variable: MODEL_CHOICE=family/size becomes the FAMILY and MODEL that upstream's entry point reads.
echo "[!] Experimental, unofficial Strata build for old hardware. Use at your own risk." >&2
case "${MODEL_CHOICE:-}" in
  "" | custom) ;;                                  # FAMILY and MODEL as given
  auto) unset FAMILY MODEL ;;
  */*) export FAMILY="${MODEL_CHOICE%%/*}" MODEL="${MODEL_CHOICE#*/}" ;;
  *) echo "[X] MODEL_CHOICE=$MODEL_CHOICE is not family/size, auto or custom." >&2; exit 2 ;;
esac
exec "${UPSTREAM_ENTRYPOINT:-/opt/strata/entrypoint.sh}" "$@"
