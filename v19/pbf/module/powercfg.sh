#!/system/bin/sh
# SPDX-License-Identifier: MIT
# Original sagit implementation; references are documented in ../README.md.
set -u
MODDIR=$(CDPATH= cd -- "${0%/*}" && pwd)
# A root prefix permits host-side fake-sysfs tests, never needed on device.
FS=${PBF_FS_ROOT:-}
STATE="$MODDIR/state"
CPU="$FS/sys/devices/system/cpu"
CMD=${1:-status}
say() { printf '%s\n' "$*"; }
die() { say "ERROR: $*" >&2; exit 1; }
readval() { cat "$1"; }
bootid() { cat "$FS/proc/sys/kernel/random/boot_id"; }
policies() {
  if [ -d "$CPU/cpufreq/policy0" ]; then
    printf '%s\n' "$CPU"/cpufreq/policy*
  else
    printf '%s\n' "$CPU/cpu0/cpufreq" "$CPU/cpu4/cpufreq"
  fi
}
snapshot() {
  key=${1#"$FS"}
  [ -f "$STATE/original$key" ] && return 0
  mkdir -p "$STATE/original${key%/*}" || return 1
  cat "$1" > "$STATE/original$key" || return 1
  printf '%s\n' "$key" >> "$STATE/paths"
}
writeval() {
  path=$1; value=$2
  [ -f "$path" ] && [ -w "$path" ] || return 1
  snapshot "$path" || return 1
  printf '%s\n' "$value" > "$path" || return 1
}
must() { writeval "$1" "$2" || return 1; }
optional() {
  [ -e "$1" ] || return 0
  if ! writeval "$1" "$2"; then
    say "WARN: 写入失败 $1" >&2
    return 1
  fi
}
replay() {
  case "$1" in
    /sys/module/cpu_boost/parameters/input_boost_freq|/sys/module/msm_performance/parameters/cpu_min_freq)
      # CAF getters append a space, but their setters reject trailing tokens.
      saved=$(awk '{$1=$1; print}' "$STATE/original$1") || return 1
      printf '%s\n' "$saved" > "$FS$1" ;;
    *) cat "$STATE/original$1" > "$FS$1" ;;
  esac
}
# Select an actual OPP <= requested cap, independent of ROM/DTB revision.
opp() {
  awk -v cap="$2" 'BEGIN {best=0; low=0} {
    for(i=1;i<=NF;i++) if($i ~ /^[0-9]+$/ && $i>0) {
      if(low==0 || $i<low) low=$i;
      if($i<=cap && $i>best) best=$i
    }
  } END {if(low==0) exit 1; print best ? best : low}' "$1"
}
check_device() {
  [ "$(getprop ro.product.device)" = sagit ] || die '仅支持 sagit'
  [ "$(getprop sys.boot_completed)" = 1 ] || die '等待系统启动完成后再切换'
  uname -r | awk '/^4\.4\.302/ {ok=1} END {exit !ok}' || die '要求 v19 系列 4.4.302 内核'
}
prepare_state() {
  id=$(bootid) || return 1
  if [ -f "$STATE/boot_id" ] && [ "$(cat "$STATE/boot_id")" != "$id" ]; then
    rm -rf "$STATE" || return 1
  fi
  mkdir -p "$STATE" || return 1
  printf '%s\n' "$id" > "$STATE/boot_id"
}
restore_state() {
  [ -f "$STATE/paths" ] || return 0
  [ "$(cat "$STATE/boot_id")" = "$(bootid)" ] || {
    say '旧启动的快照不可回放；本次启动尚未应用。'; return 1;
  }
  restore_failed=0
  rm -f "$STATE/restore-errors"
  # Widen limits first, so f -> p -> restore cannot violate min <= max.
  for pol in $(policies); do
    [ -f "$STATE/original${pol#"$FS"}/scaling_max_freq" ] || continue
    cat "$pol/cpuinfo_min_freq" > "$pol/scaling_min_freq" || restore_failed=1
    cat "$pol/cpuinfo_max_freq" > "$pol/scaling_max_freq" || restore_failed=1
  done
  gpu="$FS/sys/class/kgsl/kgsl-3d0/devfreq"
  if [ -f "$STATE/original/sys/class/kgsl/kgsl-3d0/devfreq/max_freq" ]; then
    opp "$gpu/available_frequencies" 0 > "$gpu/min_freq" || restore_failed=1
    opp "$gpu/available_frequencies" 9999999999 > "$gpu/max_freq" || restore_failed=1
  fi
  # Migration sysctls validate down <= up on each write.
  down="$FS/proc/sys/kernel/sched_downmigrate"
  [ ! -f "$STATE/original/proc/sys/kernel/sched_downmigrate" ] ||
    printf '0\n' > "$down" || restore_failed=1
  # Reverse first-write order: interactive settings before original governor.
  awk '{a[NR]=$0} END {for(i=NR;i>0;i--) print a[i]}' "$STATE/paths" |
    while IFS= read -r key; do
      case "$key" in /proc/sys/kernel/sched_downmigrate) continue ;; esac
      if ! replay "$key"; then
        printf '%s\n' "$key" >> "$STATE/restore-errors"
      fi
    done
  if [ -f "$STATE/original/proc/sys/kernel/sched_downmigrate" ]; then
    cat "$STATE/original/proc/sys/kernel/sched_downmigrate" > "$down" || restore_failed=1
  fi
  [ ! -s "$STATE/restore-errors" ] || restore_failed=1
  if [ "$restore_failed" = 0 ]; then
    rm -rf "$STATE"
    say '已恢复本次启动首次应用前的参数。'
  else
    say 'ERROR: 部分参数恢复失败；保留快照，请禁用模块并重启。' >&2
    return 1
  fi
}
preflight() {
  count=0
  for pol in $(policies); do
    [ -d "$pol" ] || return 1
    case " $(cat "$pol/related_cpus") " in
      ' 0 1 2 3 '|' 4 5 6 7 ') ;;
      *) say "ERROR: 不支持的 CPU 拓扑 $pol" >&2; return 1 ;;
    esac
    case " $(cat "$pol/scaling_available_governors") " in
      *' interactive '*) ;; *) return 1 ;;
    esac
    for node in scaling_governor scaling_min_freq scaling_max_freq; do
      [ -w "$pol/$node" ] || return 1
    done
    opp "$pol/scaling_available_frequencies" 9999999 >/dev/null || return 1
    count=$((count + 1))
  done
  [ "$count" = 2 ]
}
tune_interactive() {
  tun=$1; high=$2
  must "$tun/boost" 0 || return 1
  must "$tun/hispeed_freq" "$high" || return 1
  must "$tun/target_loads" "$target" || return 1
  must "$tun/go_hispeed_load" "$go" || return 1
  must "$tun/timer_rate" 20000 || return 1
  must "$tun/min_sample_time" "$sample" || return 1
  must "$tun/above_hispeed_delay" "$delay" || return 1
  must "$tun/boostpulse_duration" "$pulse" || return 1
  must "$tun/io_is_busy" 0 || return 1
  # Use idle accounting on this HMP build. Do not assume WALT is available.
  optional "$tun/use_migration_notif" 0 || return 1
  optional "$tun/use_sched_load" 0 || return 1
  optional "$tun/enable_prediction" 0 || return 1
  optional "$tun/max_freq_hysteresis" 0 || return 1
  optional "$tun/fast_ramp_down" 1 || return 1
  optional "$tun/timer_slack" 40000 || return 1
}
apply_mode() {
  case "$mode" in
    p) little_cap=1248000; big_cap=1497600; little_high=748800; big_high=806400
       target=95; go=95; sample=20000; delay=60000; pulse=0
       input_l=0; input_b=0; input_ms=0; up=90; down=75; gpu_cap=342000000 ;;
    b) little_cap=1747200; big_cap=2208000; little_high=1036800; big_high=1190400
       target=85; go=90; sample=40000; delay=40000; pulse=40000
       input_l=1036800; input_b=0; input_ms=40; up=80; down=60; gpu_cap=560000000 ;;
    f) little_cap=9999999; big_cap=9999999; little_high=1324800; big_high=1574400
       target=75; go=80; sample=40000; delay=20000; pulse=60000
       input_l=1248000; input_b=1190400; input_ms=60; up=65; down=45; gpu_cap=9999999999 ;;
    *) return 1 ;;
  esac
  # Capture limits before releasing CAF/input floors, which can change them.
  for pol in $(policies); do
    for node in scaling_governor scaling_min_freq scaling_max_freq; do
      snapshot "$pol/$node" || return 1
    done
  done
  boost="$FS/sys/module/cpu_boost/parameters"
  optional "$boost/input_boost_freq" 0 || return 1
  optional "$boost/input_boost_ms" "$input_ms" || return 1
  optional "$boost/sched_boost_on_input" 0 || return 1
  # This is the CAF perf lock floor, not the thermal limit interface.
  optional "$FS/sys/module/msm_performance/parameters/cpu_min_freq" '0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0' || return 1
  # Switch only now, after interactive initialization and boot completion.
  for pol in $(policies); do
    must "$pol/scaling_governor" interactive || return 1
    min=$(cat "$pol/cpuinfo_min_freq") || return 1
    max=$(cat "$pol/cpuinfo_max_freq") || return 1
    cpus=$(cat "$pol/related_cpus")
    case "$cpus" in
      '0 1 2 3') cap=$little_cap; high=$little_high
        [ "$input_l" = 0 ] || input_l=$(opp "$pol/scaling_available_frequencies" "$input_l") || return 1 ;;
      *) cap=$big_cap; high=$big_high
        [ "$input_b" = 0 ] || input_b=$(opp "$pol/scaling_available_frequencies" "$input_b") || return 1 ;;
    esac
    [ "$cap" -le "$max" ] || cap=$max
    cap=$(opp "$pol/scaling_available_frequencies" "$cap") || return 1
    high=$(opp "$pol/scaling_available_frequencies" "$high") || return 1
    must "$pol/scaling_min_freq" "$min" || return 1
    must "$pol/scaling_max_freq" "$cap" || return 1
    [ "$(cat "$pol/scaling_governor")" = interactive ] || return 1
    actual_max=$(cat "$pol/scaling_max_freq") || return 1
    [ "$actual_max" -le "$cap" ] || {
      say "ERROR: $pol 限频未生效，检查外部 perf lock。" >&2; return 1;
    }
    if [ -d "$pol/interactive" ]; then
      tune_interactive "$pol/interactive" "$high" || return 1
    elif [ -d "$CPU/cpufreq/interactive" ]; then
      # Shared tunables: a single, lower hispeed works for both clusters.
      shared_high=$(opp "$pol/scaling_available_frequencies" "$little_high") || return 1
      tune_interactive "$CPU/cpufreq/interactive" "$shared_high" || return 1
    else
      return 1
    fi
  done
  # Reset all CPUs to avoid old per-core requests surviving a mode switch.
  optional "$boost/input_boost_freq" "0:$input_l 1:$input_l 2:$input_l 3:$input_l 4:$input_b 5:$input_b 6:$input_b 7:$input_b" || return 1
  if [ -f "$FS/proc/sys/kernel/sched_upmigrate" ] && [ -f "$FS/proc/sys/kernel/sched_downmigrate" ]; then
    must "$FS/proc/sys/kernel/sched_downmigrate" 0 || return 1
    must "$FS/proc/sys/kernel/sched_upmigrate" "$up" || return 1
    must "$FS/proc/sys/kernel/sched_downmigrate" "$down" || return 1
  fi
  gpu="$FS/sys/class/kgsl/kgsl-3d0"
  if [ -f "$gpu/devfreq/available_frequencies" ] && [ -f "$gpu/devfreq/max_freq" ]; then
    gcap=$(opp "$gpu/devfreq/available_frequencies" "$gpu_cap") || return 1
    gmin=$(opp "$gpu/devfreq/available_frequencies" 0) || return 1
    must "$gpu/devfreq/min_freq" "$gmin" || return 1
    must "$gpu/devfreq/max_freq" "$gcap" || return 1
    actual_max=$(cat "$gpu/devfreq/max_freq") || return 1
    [ "$actual_max" -le "$gcap" ] || return 1
  else
    say 'WARN: 无 KGSL devfreq 接口，跳过 GPU 调校。' >&2
  fi
  # Deliberately leave thermal, core_ctl, cpusets and GPU force-clocks alone.
}
status() {
  say "请求档位=$(cat "$MODDIR/mode" 2>/dev/null || printf b)"
  if [ -f "$STATE/applied" ] && [ "$(cat "$STATE/boot_id")" = "$(bootid)" ]; then
    say "本次启动已应用=$(cat "$STATE/applied")"
  else
    say '本次启动尚无已应用记录'
  fi
  for pol in $(policies); do
    say "$pol"
    for node in scaling_governor scaling_cur_freq scaling_min_freq scaling_max_freq; do
      [ ! -f "$pol/$node" ] || say "  $node=$(cat "$pol/$node")"
    done
    if [ -f "$STATE/applied" ] && [ "$(cat "$pol/scaling_governor")" != interactive ]; then
      say 'WARN: 调速器已被 ROM/其他调校器覆盖。' >&2
    fi
  done
}
case "$CMD" in
  status) status; exit 0 ;;
  p|powersave) mode=p ;;
  b|balance) mode=b ;;
  f|fast) mode=f ;;
  boot) mode=$(cat "$MODDIR/mode" 2>/dev/null || printf b) ;;
  restore) mode=restore ;;
  *) die '用法: powercfg.sh p|b|f|powersave|balance|fast|status|restore' ;;
esac
case "$mode" in p|b|f|restore) ;; *) die '无效档位，未修改系统' ;; esac
[ "$(id -u)" = 0 ] || die '需要 root'
check_device
LOCK="$FS/dev/.sagit-v19-pbf-lock"
mkdir "$LOCK" 2>/dev/null || die '已有操作正在执行；异常中断后请重启'
trap 'rmdir "$LOCK"' EXIT
trap 'exit 1' HUP INT TERM
if [ "$mode" = restore ]; then
  restore_state || exit 1
  # Persist disable: restoration must not be undone by the next boot.
  touch "$MODDIR/disable"
  exit 0
fi
[ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || die '模块已禁用或待卸载'
preflight || die 'CPU 拓扑、频率表或 interactive 不可用；未写入调校'
prepare_state || die '无法保存参数快照'
if ! apply_mode; then
  say 'ERROR: 应用失败，恢复本次启动的原始参数。' >&2
  restore_state
  touch "$MODDIR/disable"
  exit 1
fi
printf '%s\n' "$mode" > "$STATE/applied"
printf '%s\n' "$mode" > "$MODDIR/mode.tmp" && mv "$MODDIR/mode.tmp" "$MODDIR/mode"
say "已应用 $mode；参数快照保存在 $STATE。"
status
