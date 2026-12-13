#!/system/bin/sh
MODDIR=${0%/*}
# service.sh runs in late_start; never switch governor during driver init.
n=0
while [ "$(getprop sys.boot_completed)" != 1 ]; do
  [ -e "$MODDIR/disable" ] && exit 0
  [ -e "$MODDIR/remove" ] && exit 0
  n=$((n + 1))
  [ "$n" -ge 150 ] && exit 1
  sleep 2
done
[ -e "$MODDIR/disable" ] && exit 0
[ -e "$MODDIR/remove" ] && exit 0
sh "$MODDIR/powercfg.sh" boot >> "$MODDIR/service.log" 2>&1
