#!/system/bin/sh
# TouchBoost A50: early post-fs-data hook (device guard and logging only).
# No kernel nodes are written here; service.sh applies input_booster after boot.

MODDIR=${0%/*}
LOG_FILE="$MODDIR/touchboost.log"

# Return 0 on supported Galaxy A50 variants, 1 otherwise.
is_a50() {
  case "$(getprop ro.product.device)" in
    a50|a50dd|a50*) return 0 ;;
  esac
  case "$(getprop ro.product.model)" in
    SM-A505*) return 0 ;;
  esac
  return 1
}

# Append a bounded log line to $MODDIR (64 KB rotation) and logcat.
log_msg() {
  [ -n "$1" ] || return 0
  if [ -f "$LOG_FILE" ]; then
    sz=$(wc -c < "$LOG_FILE" 2>/dev/null)
    sz=$(printf '%s' "$sz" | tr -d '[:space:]')
    case "$sz" in
      ''|*[!0-9]*) sz=0 ;;
    esac
    if [ "$sz" -ge 65536 ]; then
      cp -f "$LOG_FILE" "$LOG_FILE.old" 2>/dev/null
      : > "$LOG_FILE" 2>/dev/null
    fi
  fi
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE" 2>/dev/null
  log -p i -t TouchBoost "$1" 2>/dev/null
}

if ! is_a50; then
  log_msg "post-fs-data: unsupported device, skipping"
  exit 0
fi

if [ -f "$MODDIR/disabled" ] || [ "${TOUCHBOOST_DISABLE:-0}" = "1" ]; then
  log_msg "post-fs-data: opt-out active, skipping"
  exit 0
fi

log_msg "post-fs-data: device guard passed; input_booster profile deferred to service.sh"
exit 0
