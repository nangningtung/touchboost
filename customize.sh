#!/system/bin/sh
# TouchBoost A50: install-time device guard and file permissions only.

MODDIR=${0%/*}

# Use KernelSU/Magisk ui_print when available, plain echo otherwise.
tb_print() {
  if command -v ui_print >/dev/null 2>&1; then
    ui_print "$1"
  else
    echo "$1"
  fi
}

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

tb_print "TouchBoost A50: checking device"
if ! is_a50; then
  tb_print "TouchBoost A50: unsupported device"
  if command -v abort >/dev/null 2>&1; then
    abort "TouchBoost A50 supports Galaxy A50 (a50/a50dd/SM-A505*) only"
  fi
  exit 1
fi

set_perm 0 0 0755 "$MODDIR/post-fs-data.sh" "$MODDIR/service.sh" "$MODDIR/customize.sh" "$MODDIR/uninstall.sh"
set_perm 0 0 0644 "$MODDIR/module.prop" "$MODDIR/README.md"
tb_print "TouchBoost A50: installed (native input_booster touch boost active by default)"
exit 0
