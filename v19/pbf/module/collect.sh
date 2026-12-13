#!/system/bin/sh
# Read-only sampling; redirect stdout to a file on the device or host.
set -u
seconds=${1:-30}
case "$seconds" in ''|*[!0-9]*) echo '用法: collect.sh [2..300秒]' >&2; exit 1 ;; esac
[ "$seconds" -ge 2 ] && [ "$seconds" -le 300 ] || exit 1
MODDIR=${0%/*}
echo '# beginning status'
sh "$MODDIR/powercfg.sh" status
echo '# thermal zones'
for zone in /sys/class/thermal/thermal_zone*; do
  [ ! -f "$zone/type" ] || echo "$zone $(cat "$zone/type") $(cat "$zone/temp")"
done
cpu=/sys/devices/system/cpu
if [ -d "$cpu/cpufreq/policy0" ]; then
  policies="$cpu/cpufreq/policy0 $cpu/cpufreq/policy4"
else
  policies="$cpu/cpu0/cpufreq $cpu/cpu4/cpufreq"
fi
for pol in $policies; do
  echo "# time_in_state before $pol"
  cat "$pol/stats/time_in_state" 2>/dev/null
done
echo '# sample uptime policy governor current_kHz min_kHz max_kHz'
n=0
while [ "$n" -lt "$seconds" ]; do
  for pol in $policies; do
    echo "$n $(cut -d ' ' -f1 /proc/uptime) $pol $(cat "$pol/scaling_governor") $(cat "$pol/scaling_cur_freq") $(cat "$pol/scaling_min_freq") $(cat "$pol/scaling_max_freq")"
  done
  echo "# cpu_stat $n $(head -n 1 /proc/stat)"
  echo "# loadavg $n $(cat /proc/loadavg)"
  gpu=/sys/class/kgsl/kgsl-3d0/devfreq
  [ ! -f "$gpu/cur_freq" ] || echo "# gpu_Hz $n $(cat "$gpu/cur_freq")"
  n=$((n + 2))
  sleep 2
done
for pol in $policies; do
  echo "# time_in_state after $pol"
  cat "$pol/stats/time_in_state" 2>/dev/null
done
echo '# ending status'
sh "$MODDIR/powercfg.sh" status
echo '# ending thermal'
for zone in /sys/class/thermal/thermal_zone*; do
  [ ! -f "$zone/type" ] || echo "$zone $(cat "$zone/type") $(cat "$zone/temp")"
done
