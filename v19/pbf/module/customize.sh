#!/system/bin/sh
case "$(getprop ro.product.device)" in
  sagit) ;;
  *) abort "仅支持小米 6 sagit" ;;
esac
ui_print "v19 P/B/F 候选：默认 $(cat "$MODPATH/mode")，启动完成后切换 interactive"
ui_print "切换：su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh p'"
set_perm_recursive "$MODPATH" 0 0 0755 0644
for script in powercfg.sh service.sh uninstall.sh collect.sh bugreport.sh; do
  set_perm "$MODPATH/$script" 0 0 0755
done
