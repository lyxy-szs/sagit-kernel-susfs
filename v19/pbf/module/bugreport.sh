#!/system/bin/sh
# Collect locally only. The user decides which logs to attach to an issue.
set -u
umask 077
[ "$(id -u)" = 0 ] || { echo '需要 root' >&2; exit 1; }
MODDIR=$(CDPATH= cd -- "${0%/*}" && pwd)
stamp=$(date +%Y%m%d-%H%M%S)
name="sagit-pbf-logs-$stamp-$$"
work="/data/local/tmp/$name"
out="/sdcard/Download/$name.tar.gz"
mkdir -p "$work/pstore" /sdcard/Download || exit 1
{
  date
  uname -a
  cat /proc/version /proc/uptime
  for prop in ro.product.device ro.build.version.release ro.build.display.id ro.build.fingerprint sys.boot_completed; do
    printf '%s=' "$prop"
    getprop "$prop"
  done
} > "$work/device.txt" 2>&1
cp "$MODDIR/module.prop" "$MODDIR/mode" "$work/" 2>/dev/null
if [ -f "$MODDIR/service.log" ]; then
  tail -n 500 "$MODDIR/service.log" > "$work/service.log" 2>&1
fi
sh "$MODDIR/powercfg.sh" status > "$work/status.txt" 2>&1
echo '正在采样 30 秒，保持当前测试场景。'
sh "$MODDIR/collect.sh" 30 > "$work/sampling.txt" 2>&1
cat /proc/meminfo > "$work/meminfo.txt" 2>&1
dmesg > "$work/dmesg.txt" 2>&1
logcat -b all -d -t 2000 > "$work/logcat.txt" 2>&1
for file in /sys/fs/pstore/*; do
  [ ! -f "$file" ] || cp "$file" "$work/pstore/"
done
cat > "$work/README.txt" <<'EOF'
本包为用户主动采集，不会自动上传。
sampling.txt：本次 30 秒 CPU/GPU/温度/驻留采样。
device.txt/status.txt/service.log：版本、档位与启动应用信息。
dmesg.txt/logcat.txt：采集时可获取的内核/系统日志，可能含个人信息。
pstore/：若非空，可能属于上一次或更早启动，不能仅凭存在就归因本次故障。
若日志被系统权限限制，错误信息会保留；空日志不等于没有故障。
提交前检查个人信息，Issue 中另写机型、ROM、档位、复现步骤和故障时间。
EOF
if tar -czf "$out" -C /data/local/tmp "$name"; then
  rm -rf "$work"
  echo "日志已保存：$out"
  echo '提交 Issues 前请检查并隐藏个人信息；本脚本不会自动上传。'
else
  echo "打包失败，原始日志保留在 $work" >&2
  exit 1
fi
