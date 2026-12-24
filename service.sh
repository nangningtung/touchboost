#!/system/bin/sh
# TouchBoost A50: native Samsung input_booster touch CPU boost.
# Shell-only. Writes only the four verified input_booster nodes, after
# sys.boot_completed=1 and display ON. No other kernel nodes are touched.

MODDIR=${0%/*}
LOG_FILE="$MODDIR/touchboost.log"
ORIG_DIR="$MODDIR/orig"
BASELINE_FILE="$MODDIR/input_booster.baseline"

# --- Tunable profile (verified on Galaxy A50 SM-A505F / Exynos 9610) ---------
# Available big (cpu4-7) kHz: 2314000 2210000 2184000 2080000 1976000 1898000
#   1760000 1664000 1508000 1456000 1350000 1248000 1144000 1040000
# Available little (cpu0-3) kHz: 1742000 1638000 1534000 1456000 1326000
#   1222000 1118000 1053000 910000 806000 702000
# freq line format: <level_id> <big_khz> <little_khz> <mif_khz> <int_khz> <hmp_boost> <dma_latency>
# time line format: <level_id> <head_ms> <tail_ms> <phase_ms>
# Each entry is written as a separate single-line write (kernel parses only the
# first newline-delimited entry per store).
TOUCH_FREQ_NODE=/sys/devices/virtual/input_booster/touch/freq
TOUCH_TIME_NODE=/sys/devices/virtual/input_booster/touch/time
MULTI_FREQ_NODE=/sys/devices/virtual/input_booster/multitouch/freq
MULTI_TIME_NODE=/sys/devices/virtual/input_booster/multitouch/time

# touch head: level 2, 200 ms head phase, big 1976000 / little 1456000
TOUCH_FREQ_HEAD="2 1976000 1456000 0 0 1 0"
TOUCH_TIME_HEAD="2 200 0 0"
# touch tail: level 3, 800 ms tail phase, big 1508000 / little 1118000
TOUCH_FREQ_TAIL="3 1508000 1118000 0 0 1 0"
TOUCH_TIME_TAIL="3 0 800 0"
# multitouch head: level 1, 1000 ms head phase, big 1976000 / little 1456000
MULTI_FREQ_HEAD="1 1976000 1456000 0 0 1 0"
MULTI_TIME_HEAD="1 1000 0 0"
# multitouch tail: level 2, 800 ms tail phase, big 1508000 / little 1118000
MULTI_FREQ_TAIL="2 1508000 1118000 0 0 1 0"
MULTI_TIME_TAIL="2 0 800 0"

# Environment switches (default: active, real writes).
TOUCHBOOST_DISABLE=${TOUCHBOOST_DISABLE:-0}
TOUCHBOOST_DRY_RUN=${TOUCHBOOST_DRY_RUN:-0}
for arg in "$@"; do
  case "$arg" in
    --dry-run) TOUCHBOOST_DRY_RUN=1 ;;
  esac
done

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

tb_is_dry_run() {
  [ "$TOUCHBOOST_DRY_RUN" = "1" ]
}

tb_is_disabled() {
  [ -f "$MODDIR/disabled" ] || [ "$TOUCHBOOST_DISABLE" = "1" ]
}

tb_display_on() {
  dumpsys display 2>/dev/null | grep -m1 'mScreenState=ON' >/dev/null 2>&1
}

# Bounded wait for boot completion (120 x 5 s).
tb_wait_boot() {
  wb_i=0
  while [ "$wb_i" -lt 120 ]; do
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; then
      return 0
    fi
    wb_i=$((wb_i + 1))
    sleep 5
  done
  return 1
}

# Bounded wait for display ON (120 x 5 s); sleeps between checks.
tb_wait_display_on() {
  wd_i=0
  while [ "$wd_i" -lt 120 ]; do
    if tb_display_on; then
      return 0
    fi
    wd_i=$((wd_i + 1))
    sleep 5
  done
  return 1
}

# Copy one current node value into a staging file.
tb_copy_node_to_file() {
  cn_src=$1
  cn_dst=$2
  cn_val=$(cat "$cn_src" 2>/dev/null)
  [ -n "$cn_val" ] || return 1
  printf '%s\n' "$cn_val" > "$cn_dst" 2>/dev/null || return 1
  [ -s "$cn_dst" ] || return 1
  return 0
}

# Save the four original node values once, before any profile write.
# Published via staging directory rename plus a separate baseline marker.
tb_save_baseline() {
  [ -f "$BASELINE_FILE" ] && return 0
  sb_tmp="$MODDIR/orig.tmp.$$"
  rm -rf "$sb_tmp" 2>/dev/null
  mkdir -p "$sb_tmp" 2>/dev/null || {
    log_msg "baseline: cannot create staging directory $sb_tmp"
    return 1
  }
  if ! tb_copy_node_to_file "$TOUCH_FREQ_NODE" "$sb_tmp/touch_freq" \
    || ! tb_copy_node_to_file "$TOUCH_TIME_NODE" "$sb_tmp/touch_time" \
    || ! tb_copy_node_to_file "$MULTI_FREQ_NODE" "$sb_tmp/multi_freq" \
    || ! tb_copy_node_to_file "$MULTI_TIME_NODE" "$sb_tmp/multi_time"; then
    rm -rf "$sb_tmp" 2>/dev/null
    log_msg "baseline: failed to read one or more input_booster nodes"
    return 1
  fi
  rm -rf "$ORIG_DIR" 2>/dev/null
  if ! mv "$sb_tmp" "$ORIG_DIR" 2>/dev/null; then
    rm -rf "$sb_tmp" 2>/dev/null
    log_msg "baseline: failed to publish $ORIG_DIR"
    return 1
  fi
  sb_tmpb="${BASELINE_FILE}.tmp.$$"
  if ! printf 'saved\n' > "$sb_tmpb" 2>/dev/null || ! mv -f "$sb_tmpb" "$BASELINE_FILE" 2>/dev/null; then
    rm -f "$sb_tmpb" 2>/dev/null
    log_msg "baseline: failed to write $BASELINE_FILE"
    return 1
  fi
  log_msg "baseline: saved original input_booster values to $ORIG_DIR"
  return 0
}

# Write exactly one entry line to a node.
tb_write_line() {
  wl_path=$1
  wl_line=$2
  printf '%s\n' "$wl_line" > "$wl_path" 2>/dev/null
}

# Check that a read-back table contains the expected entry line.
tb_readback_has_line() {
  rh_path=$1
  rh_line=$2
  rh_val=$(cat "$rh_path" 2>/dev/null) || return 1
  [ -n "$rh_val" ] || return 1
  printf '%s\n' "$rh_val" | tr '|' '\n' | grep -Fx "$rh_line" >/dev/null 2>&1
}

# Apply one table's two entry lines separately, then verify readback.
tb_apply_table() {
  at_name=$1
  at_path=$2
  at_head=$3
  at_tail=$4
  if tb_is_dry_run; then
    log_msg "dry-run: would write $at_path line 1: $at_head"
    log_msg "dry-run: would write $at_path line 2: $at_tail"
    return 0
  fi
  if [ ! -e "$at_path" ]; then
    log_msg "apply: $at_name node missing: $at_path"
    return 1
  fi
  if ! tb_write_line "$at_path" "$at_head"; then
    log_msg "apply: $at_name write failed line 1: $at_head"
    return 1
  fi
  if ! tb_write_line "$at_path" "$at_tail"; then
    log_msg "apply: $at_name write failed line 2: $at_tail"
    return 1
  fi
  at_ok=1
  if ! tb_readback_has_line "$at_path" "$at_head"; then
    log_msg "apply: $at_name readback missing line 1: $at_head"
    at_ok=0
  fi
  if ! tb_readback_has_line "$at_path" "$at_tail"; then
    log_msg "apply: $at_name readback missing line 2: $at_tail"
    at_ok=0
  fi
  if [ "$at_ok" = "1" ]; then
    log_msg "apply: $at_name OK"
    return 0
  fi
  log_msg "apply: $at_name readback mismatch at $at_path"
  return 1
}

tb_apply_profile() {
  ap_rc=0
  tb_apply_table "touch/freq" "$TOUCH_FREQ_NODE" "$TOUCH_FREQ_HEAD" "$TOUCH_FREQ_TAIL" || ap_rc=1
  tb_apply_table "touch/time" "$TOUCH_TIME_NODE" "$TOUCH_TIME_HEAD" "$TOUCH_TIME_TAIL" || ap_rc=1
  tb_apply_table "multitouch/freq" "$MULTI_FREQ_NODE" "$MULTI_FREQ_HEAD" "$MULTI_FREQ_TAIL" || ap_rc=1
  tb_apply_table "multitouch/time" "$MULTI_TIME_NODE" "$MULTI_TIME_HEAD" "$MULTI_TIME_TAIL" || ap_rc=1
  return "$ap_rc"
}

# --- Entry point -------------------------------------------------------------

if ! is_a50; then
  log_msg "service: unsupported device, exiting"
  exit 0
fi

log_msg "service: starting (disabled=$TOUCHBOOST_DISABLE dry_run=$TOUCHBOOST_DRY_RUN)"

if ! tb_wait_boot; then
  log_msg "service: boot not completed within timeout, exiting without writes"
  exit 0
fi

if tb_is_disabled; then
  log_msg "service: disabled by opt-out file or env; skipping all writes"
  exit 0
fi

if ! tb_wait_display_on; then
  log_msg "service: display not ON within timeout, exiting without writes"
  exit 0
fi

if tb_is_disabled; then
  log_msg "service: disabled before apply; skipping all writes"
  exit 0
fi

if tb_is_dry_run; then
  if [ -f "$BASELINE_FILE" ]; then
    log_msg "dry-run: baseline present at $BASELINE_FILE; saved originals kept"
  else
    log_msg "dry-run: would save original values from the four nodes into $ORIG_DIR before first write"
  fi
  tb_apply_profile
  log_msg "dry-run: finished with zero sysfs writes"
  exit 0
fi

if ! tb_save_baseline; then
  log_msg "service: baseline save failed; aborting without sysfs writes"
  exit 1
fi

if tb_apply_profile; then
  log_msg "service: input_booster profile applied and verified"
  exit 0
fi

log_msg "service: input_booster profile finished with one or more failures"
exit 1
