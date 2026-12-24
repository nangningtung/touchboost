#!/system/bin/sh
# TouchBoost A50: restore saved input_booster values and clean module state.

MODDIR=${0%/*}
LOG_FILE="$MODDIR/touchboost.log"
ORIG_DIR="$MODDIR/orig"
BASELINE_FILE="$MODDIR/input_booster.baseline"

TOUCH_FREQ_NODE=/sys/devices/virtual/input_booster/touch/freq
TOUCH_TIME_NODE=/sys/devices/virtual/input_booster/touch/time
MULTI_FREQ_NODE=/sys/devices/virtual/input_booster/multitouch/freq
MULTI_TIME_NODE=/sys/devices/virtual/input_booster/multitouch/time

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

# Split one saved pipe-joined table value and write each entry as its own line.
tb_restore_node() {
  rn_name=$1
  rn_path=$2
  rn_src=$3
  if [ ! -f "$rn_src" ]; then
    log_msg "uninstall: missing saved original for $rn_name"
    return 1
  fi
  rn_saved=$(cat "$rn_src" 2>/dev/null)
  if [ -z "$rn_saved" ]; then
    log_msg "uninstall: empty saved original for $rn_name"
    return 1
  fi
  if [ ! -e "$rn_path" ]; then
    log_msg "uninstall: node missing for $rn_name: $rn_path"
    return 1
  fi
  rn_remaining=$rn_saved
  rn_rc=0
  while :; do
    case "$rn_remaining" in
      *'|'*)
        rn_line=${rn_remaining%%|*}
        rn_remaining=${rn_remaining#*|}
        ;;
      *)
        rn_line=$rn_remaining
        rn_remaining=""
        ;;
    esac
    if [ -n "$rn_line" ]; then
      if printf '%s\n' "$rn_line" > "$rn_path" 2>/dev/null; then
        log_msg "uninstall: $rn_name wrote original line: $rn_line"
      else
        log_msg "uninstall: $rn_name restore write failed: $rn_line"
        rn_rc=1
      fi
    fi
    [ -n "$rn_remaining" ] || break
  done
  return "$rn_rc"
}

if ! is_a50; then
  log_msg "uninstall: unsupported device, skipping kernel restore"
  exit 0
fi

if [ -f "$BASELINE_FILE" ]; then
  ru_rc=0
  tb_restore_node "touch/freq" "$TOUCH_FREQ_NODE" "$ORIG_DIR/touch_freq" || ru_rc=1
  tb_restore_node "touch/time" "$TOUCH_TIME_NODE" "$ORIG_DIR/touch_time" || ru_rc=1
  tb_restore_node "multitouch/freq" "$MULTI_FREQ_NODE" "$ORIG_DIR/multi_freq" || ru_rc=1
  tb_restore_node "multitouch/time" "$MULTI_TIME_NODE" "$ORIG_DIR/multi_time" || ru_rc=1
  if [ "$ru_rc" = "0" ]; then
    log_msg "uninstall: input_booster originals restored"
  else
    log_msg "uninstall: one or more input_booster restores failed (best effort)"
  fi
else
  log_msg "uninstall: no baseline file; skipping input_booster restore"
fi

rm -f "$LOG_FILE" "$LOG_FILE.old" "$BASELINE_FILE" 2>/dev/null
rm -rf "$ORIG_DIR" 2>/dev/null
exit 0
