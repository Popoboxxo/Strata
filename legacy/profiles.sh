# Sourced by entrypoint.sh. STRATA_LEGACY_PROFILE picks a combination that was started and measured on real hardware;
# it replaces the fields it names. "none" or empty leaves every field as it is.
# A new profile: add it here and to the template's dropdown, with what it was measured on.

use() {   # use NAME VALUE
  eval "old=\${$1:-}"
  [ "$old" = "$2" ] || echo "[profile] $1: ${old:-unset} -> $2"
  export "$1=$2"
}

case "${STRATA_LEGACY_PROFILE:-}" in
  "" | none) ;;
  # 5 GB Pascal card, 120 GB RAM, CPU without AVX2: about 21 tokens/s, 23,500-token prompt read in about 2 minutes
  pascal-5gb-ornith)
    echo "[profile] $STRATA_LEGACY_PROFILE is active and replaces the model and memory fields."
    use MODEL_CHOICE ornith/Q4_K_M
    use CONTEXT 32k
    use KV int8
    use DRAFTING off
    use VISION off
    use PARALLEL 1
    [ -z "${MODEL_PATH:-}" ] || { echo "[profile] MODEL_PATH is ignored."; unset MODEL_PATH; }
    ;;
  *) echo "[X] STRATA_LEGACY_PROFILE=$STRATA_LEGACY_PROFILE is not known. Known: none, pascal-5gb-ornith." >&2; exit 2 ;;
esac
