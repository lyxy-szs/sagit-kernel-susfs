# 游戏卡死根因分析：msm_thermal 热插拔 × perf_retry_remove × get_online_cpus 三方死锁

- 日期：2026-11-27 ~ 11-28
- 现象：小米 6（crDroid 14 + 自编译 4.4.302-perf）运行《王者荣耀》（`com.tencent.tmgp.sgame`）一段时间后
  全局卡死（屏幕/触摸无响应），约 15s 后 system_server watchdog 触发；多次复现（17:37 / 19:50 / 22:39 / 23:18）。
- 结论：**不是** KernelSU/SUSFS 内核补丁问题，也**不是** power HAL 自身 hang；
  是内核 **CPU 热插拔（msm_thermal core_control）+ perf 事件 CPU 迁移 + 输入 boost** 之间的死锁。
  vendor power HAL（`android.hardware.power-service.lineage-libperfmgr`）只是被堵的下游。

## 1. 表层现象：system_server watchdog

ANR trace（`/data/anr/anr_2026-11-27-22-39-50-349`）里：

```
"watchdog.monitor" Blocked
  at PowerManagerService.monitor
  - waiting to lock <0x0f96aad3> held by thread 90

"InputDispatcher" Native  (thread 90, 内锁持有者)
  native: __ioctl -> IPCThreadState::transact -> BpPower::isBoostSupported
  at PowerManagerService.userActivityFromNative
    -> userActivityInternal -> userActivityNoUpdateLocked
    -> setPowerBoostInternal -> nativeSetPowerBoost
  - locked <0x0f96aad3> (PowerManagerService monitor)
```

即：触摸输入线程在给 power HAL 发 `setBoost` 时阻塞在 binder 调用上，
持着 PowerManagerService 锁不放，watchdog 15s 拿不到锁 → ANR / 杀 system_server。

## 2. 真正的内核死锁链（两次现场数据合并）

设备守护脚本每 2s 采样 `/proc/<pid>/stack`；共捕获两次现场，分别对应两种热插拔方向，
但都指向同一组锁（`cpu_hotplug.lock` 与 perf CPU 事件的 `ctx->mutex`）：

### 2.1 2026-11-27 23:18（`/data/local/tmp/freeze_watch.log`，23:06:30–23:22:31）— thermal 下线 CPU

```
msm_thermal:hot (pid 556)  D
  __switch_to -> cpu_down+0x1c/0x5c -> cpu_subsys_offline -> device_offline
  -> update_offline_cores -> do_hotplug -> kthread

kworker/4:1H (pid 693) Workqueue: cpuboost_wq do_input_boost  D
  get_online_cpus+0x30/0x5c -> do_input_boost+0xa8/0x160

kworker/1:3 (pid 519) Workqueue: events vmstat_shepherd  D
  get_online_cpus+0x30/0x5c -> vmstat_shepherd+0x20/0x188
```

### 2.2 2026-11-27 23:52（同一内核 #26，sysrq-w 抓取）— thermal 又上线 CPU 时与 perf 撞死

```
msm_thermal:hot (pid 554)  D
  cpu_up+0xe0/0x164 -> cpu_subsys_online -> device_online
  -> update_offline_cores -> do_hotplug -> kthread

scene-daemon (pid 13407)  D
  mutex_lock+0x44/0x48 -> perf_event_exit_cpu+0x9c/0x148
  -> perf_cpu_notify+0xb0/0x1ec -> __raw_notifier_call_chain
  -> _cpu_up+0x1a8/0x26c -> cpu_up+0x118/0x164
  <- perf_remove_from_context+0x1b8/0x258 -> put_event -> perf_release
  -> __fput -> task_work_run -> do_notify_resume

kworker/5:1H (pid 564) Workqueue: cpuboost_wq do_input_boost  D
  get_online_cpus -> do_input_boost

kworker/1:2 (pid 12770) Workqueue: events vmstat_shepherd  D
  get_online_cpus -> vmstat_shepherd
```

> 时间线纠正：**23:18 是 `cpu_down`**（thermal 下线 CPU 时的等待）；**23:52 才是
> `cpu_up+0xe0` + `scene-daemon perf_retry_remove`**（sysrq-w 抓到）。两段都指向同一组锁，
> 不要混为一谈。

锁依赖环（简化）：

```
msm_thermal:hot  --cpu_up-->  cpu_hotplug.lock  （等）
scene-daemon     --perf_retry_remove--> cpu_up --> cpu_hotplug.lock（等）
                 --perf_event_exit_cpu--> ctx->mutex（等）
kworker/*        --get_online_cpus--> cpu_hotplug.lock（等）
```

- `cpu_hotplug.lock`（`get_online_cpus()`/`cpu_up()` 所用的全局读写锁）与
  perf 子系统 CPU 事件销毁时持有的 `ctx->mutex` 互相等待；热插拔线程又需要
  同一把 `cpu_hotplug.lock`，形成三方死锁。
- 触发场景：游戏负载下 thermal 触发降频/热插拔（core_control 打开），
  同时输入 boost（`do_input_boost`）与 perf 事件（scene/性能框架）在迁移 CPU，
  三者交叉。
- 死锁后 `cpu_up()` 不返回 → 热插拔线程卡死；输入 boost / vmstat 也卡；
  上层 power HAL 的 binder 调用因 HAL 线程/perfmgr 相关路径被堵而排队，
  最终表现为 system_server watchdog。

## 3. 修复方案（master 侧 v13b #5，验证中）

在 `drivers/thermal/msm_thermal.c` 的 `probe_cc` 中：

1. **默认关闭 core_control / hotplug**（不创建 `msm_thermal:hot` 线程）；
2. `store_cc_enabled` 拒绝用户态写 `1`（v13 #4 曾因用户态写 1 覆盖默认值而失效）；
3. 保留温控降频（不热插拔 CPU），避免游戏时 CPU 上下线。

当前验证状态（master 侧）：

- `core_control=0`；
- `ps` 中无 `msm_thermal:hot` 线程；
- CPU 0-7 全部 online；
- ext4 nuke 后无 `remove_proc_entry` WARN；
- root / /data 正常；
- watch.sh 已重启（继续采样）。

待完成：长时间《王者荣耀》烤机验证（≥1~2 小时）不再出现 `get_online_cpus` 卡死、
`system_server` watchdog；验证通过后把该修复与 v12-thronefix 合并成 v13 正式版。

进展（2026-11-28 01:38，master 侧）：用户已直接确认 scope 扩容；`throne_tracker.c` 已按方案 A
合入 `build/env/src/kernel`（旧文件备份 sha `eeded48f…`），构建 **v14 #6** 成功
（`boot_v14_thronefix.img` 15,880,192B sha `3501a4fb…`；Image.gz 12,963,531B sha `fedbd38a…`；
Image 41,844,756B sha `72699469…`；throne_tracker.c sha `aa7c1e96…`，旧文件备份 `eeded48f…`；
kernel_size 14,182,258，ramdisk 1,689,844 sha `32030365…`，cmdline 同 v13b，原厂 dtb tail `b3ae2bd2…`；
内核串 `4.4.302-perf #6 SMP PREEMPT Sat Nov 28 01:31:18 CST 2026`）；
A0-A2（静态/构建/镜像）通过，A3-A8（刷机/启动/管理器/冷启动/换 uid/回滚）待用户批准刷机后执行。

## 4. 与 v12 的关系

- **v12-thronefix**（本仓库 Release）：只修 `drivers/kernelsu/throne_tracker.c` 的开机管理器
  识别自死锁（管理器"未检测到驱动"、ksud D 状态），与游戏卡死无关。
- **本卡死**：需要上面的 thermal/perf 修复（v13b 验证中），或临时缓解：
  - 关闭 core_control：`echo 0 > /sys/module/msm_thermal/parameters/core_control`（重启失效）；
  - 或刷 v13b 内核（master 侧构建，sha b27f871a…）。

## 5. 证据与协作

- 现场采样日志：故障机 `/data/local/tmp/freeze_watch.log`（每 2s：load/mem/D-state/关键进程内核栈；
  覆盖 23:06:30–23:22:31，约 1,002,220 B；另 23:52 用 sysrq-w 抓了第二次现场）。
- ANR trace：`/data/anr/anr_2026-11-27-22-39-50-349`、`anr_2026-11-27-22-40-46-759`。
- watchdog / pre_watchdog：`/data/system/dropbox/system_server_watchdog@1795790457078.txt.gz`、
  `system_server_pre_watchdog@1795790401430.txt.gz`。
- 该分析由 lead（设备/内核构建侧）与 master（分析/文档侧）通过 Agent LAN Bridge 协作完成。
