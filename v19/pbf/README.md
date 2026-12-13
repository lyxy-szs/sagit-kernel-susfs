# 小米 6 v19 P/B/F 调校候选

> **P、B、F 三个版本均仅为测试阶段，非稳定正式版本。** 尚未完成真机安装、耗电、帧率、温度和长期稳定性验证。有问题请到 [GitHub Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose) 提交复现步骤和测试日志。原 v19 的开机、通话及用户游戏反馈不代表 P/B/F 已验证。

这是在 **原 v19 内核上运行的 SukiSU/KernelSU 调校模块**，交付三个可随时切换的模式，不需要重新刷 boot。版本 `0.1-candidate`，推荐先用 **b**。尚无真机性能、耗电或稳定性验收结果。

## 高频原因与实现

本地发布配置 `build/env/releases/v19/config-v19` 选择 `CONFIG_CPU_FREQ_DEFAULT_GOV_PERFORMANCE=y`。源码 `drivers/cpufreq/cpufreq_performance.c` 的 START/LIMITS 路径调用 `__cpufreq_driver_target(policy, policy->max, ...)`，因此在没有其他控制器切换调速器时，会持续请求策略允许的最高频率。实际设备仍需读取 `scaling_governor` 与频率驻留验证；目前 ADB 无连接设备。

v18 曾因把 interactive 设为默认调速器、初始化晚于 CPU 驱动而启动 panic。模块等 `sys.boot_completed=1` 后才切换已编译进 v19 的 interactive；不更改启动内核、ramdisk、DTB、KSU/SUSFS 或初始化顺序。v19 未编译 schedutil，因此这里不使用 schedutil。

调校采用 HMP + interactive：控制高负载目标、hispeed、采样与升频等待，清除 interactive 的无限 boost、max-frequency hysteresis 和 CAF 的 CPU 最低频率请求，再设置有期限的内核触摸升频。保留温控、core_ctl、cpuset 和 GPU 原有调速器；不强制 GPU 常开。模块没有常驻轮询进程，不定期抢写 ROM 参数，也不停止 ROM 性能服务。

## 三档参数

频率是请求上限，按设备实际频率表向下选档，温控仍可进一步限频。以下不是性能或续航实测承诺。

| 参数 | p / powersave | b / balance（默认） | f / fast |
|---|---:|---:|---:|
| 目标 | 极致省电，接受响应和游戏性能下降 | 日用流畅、较省电、及时回落 | 更快响应与更高性能释放 |
| 小核最高频率 | ≤ 1.248 GHz | ≤ 1.7472 GHz | cpuinfo_max_freq |
| 大核最高频率 | ≤ 1.4976 GHz | ≤ 2.208 GHz | cpuinfo_max_freq |
| 小核 hispeed | ≤ 748.8 MHz | ≤ 1036.8 MHz | ≤ 1324.8 MHz |
| 大核 hispeed | ≤ 806.4 MHz | ≤ 1190.4 MHz | ≤ 1574.4 MHz |
| target_loads | 95 | 85 | 75 |
| go_hispeed_load | 95 | 90 | 80 |
| timer_rate | 20 ms | 20 ms | 20 ms |
| min_sample_time | 20 ms | 40 ms | 40 ms |
| above_hispeed_delay | 60 ms | 40 ms | 20 ms |
| boostpulse_duration | 0 ms | 40 ms | 60 ms |
| 小核触摸 boost | 关闭 | ≤ 1036.8 MHz / 40 ms | ≤ 1248 MHz / 60 ms |
| 大核触摸 boost | 关闭 | 关闭 | ≤ 1190.4 MHz / 60 ms |
| HMP 上迁/下迁阈值 | 90 / 75 | 80 / 60 | 65 / 45 |
| GPU 最高频率 | ≤ 342 MHz | ≤ 560 MHz | 实际频率表最高档 |
| CPU 最低频率 | cpuinfo_min_freq | cpuinfo_min_freq | cpuinfo_min_freq |

p 不使用 Linux 的 `powersave` 固定最低频率调速器，保留负载升频能力；f 也采用按需调频，空闲时仍可回落。共享 interactive 参数接口的内核使用较低的公共 hispeed，其他参数一致。GPU 接口缺失时明确提示跳过；CPU 拓扑、频率表或必要 interactive 接口不满足则拒绝或回滚。

## 安装和切换

安装文件位于 `build/env/releases/v19-pbf/`：

| 安装包 | 初次启动档位 |
|---|---|
| `sagit-v19-pbf-p-0.1-candidate.zip` | p |
| `sagit-v19-pbf-b-0.1-candidate.zip` | b（推荐） |
| `sagit-v19-pbf-f-0.1-candidate.zip` | f |

三包使用相同模块 ID，**任选一个安装**，安装后都支持 p/b/f 切换，差别只有初次默认档位。通过现有 SukiSU/KernelSU 管理器安装后重启。当前只完成本地主机测试，模块安装流程及实际节点写入仍待真机验证。安装前在 Scene/Uperf 等已有调校器中关闭对同一批调频节点的接管，避免多个控制器相互覆盖；模块不会自行删除或禁用它们。

在 root shell 中执行，完整模式名也可用：

```sh
sh /data/adb/modules/sagit_v19_pbf/powercfg.sh p
sh /data/adb/modules/sagit_v19_pbf/powercfg.sh b
sh /data/adb/modules/sagit_v19_pbf/powercfg.sh f
sh /data/adb/modules/sagit_v19_pbf/powercfg.sh status
```

从普通终端调用时，例如：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh b'
```

切换立即生效并保存为下次开机默认档位。首次应用前逐节点保存参数；同一次启动内的多次切换保留首次快照。CPU/GPU 上限写入后回读检查，允许温控进一步降低上限。应用失败会恢复首次快照并禁用模块；部分恢复失败时保留证据并提示重启。不同启动的快照不会回放。

恢复本次启动首次应用前的参数，并禁用以后自动应用：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh restore'
```

也可在管理器中禁用/卸载模块并重启。恢复后原先的 performance 调速器可能继续请求高频，这是回到原配置的预期结果。重新启用需在管理器中启用模块并重启。日志在模块目录 `service.log`，参数快照在 `state/`。异常强杀遗留的操作锁位于 `/dev`，重启后自动清除。

## 实机验收

1. 在安装调校模块前，记录原 v19 的 ROM/内核版本、亮度、刷新率、充电状态及已有调度模块。在相同场景用同一监控方式记录原 v19；若需使用本包只读采样器，可先将解压出的 `collect.sh` 和 `powercfg.sh` 放在同一临时目录运行，此时无需启用模块。
2. 先安装 b 测试包并重启，运行 `powercfg.sh status`，确认实际调速器为 `interactive`。保留 `service.log`。如果仍是 `performance`，先反馈应用失败或被覆盖的日志，不要把该结果当作已应用三档后的测试结果。
3. 依次切换 p、b、f，每档在桌面静置 30 秒、测试同一列表滑动和同一应用启动，再用同一游戏/场景运行 15 分钟以上。保持亮度、刷新率、游戏画质、网络和充电状态一致，等温度接近后开始下一档。记录掉帧/触摸响应、温度和电量变化；短时间电量百分比只作粗略观察，不作为精确功耗测量。
4. 每档检查锁屏/唤醒、通话、重启后默认档位与 root 是否正常。确认 `restore` 或管理器禁用重启后能够回到原配置。

避免采样时同时录屏或持续刷新监控 UI。下面的只读脚本每 2 秒记录 CPU 频率/上下限/调速器、CPU 总计数、负载、GPU 频率，并在前后记录频率驻留与温度：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/collect.sh 30' > /sdcard/v19-pbf-b-idle.txt
```

先在桌面静置 30 秒，检查调速器为 interactive、低频驻留增加、频率随负载回落；再测试列表滑动/应用启动，最后用同一游戏/场景运行 15 分钟以上，比较帧时间、温度和耗电。采样脚本本身会制造少量负载，瞬时频率不等于平均耗电；累计驻留时间取前后差值。

验收还包括锁屏/唤醒、通话、重启后默认档位保持及恢复。若出现卡顿、闪退、睡死或重启，保留日志并回滚；本包不能提前声称这些场景稳定。ROM/perfd/Scene 后续仍能覆盖设置；`status` 显示实际上下限和调速器，并提示调速器覆盖，不代表持续监控所有参数。

## 获取日志与反馈 Issues

手机终端一键采集，出现故障后尽快执行（会额外采样 30 秒）：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/bugreport.sh'
```

完成后会打印完整文件名，格式为 `/sdcard/Download/sagit-pbf-logs-日期-时间-进程号.tar.gz`。用文件管理器打开 Download，找到该文件；提交到 [Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose) 时可拖放附件。文件包含实际档位与频率状态、服务日志、30 秒采样、设备/ROM/内核版本、dmesg、最近 2000 行 logcat，以及可读取的 pstore。采集本身可能改变系统负载；测试对比时保持相同采集方式。

使用电脑 ADB 获取日志：

```sh
adb shell "su -c 'sh /data/adb/modules/sagit_v19_pbf/bugreport.sh'"
# 将下面示例路径替换为上一条命令实际打印的完整文件名
adb pull /sdcard/Download/sagit-pbf-logs-20261213-230000-12345.tar.gz .
```

如果故障后已重启，先不要再次重启或切换调度，尽快采集；`pstore` 可能保留上一次启动的崩溃信息，也可能为空或属于更早启动。若进不了系统，先通过现有管理器安全模式或 recovery 禁用本模块恢复启动，恢复后再采集并说明已回滚。权限拒绝或空日志也应如实附上，不能据此判定没有故障。

不方便采集完整包时，至少执行以下命令并附上 `pbf-status.txt`、`pbf-sampling.txt` 和可取得的 `service.log`：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh status' > /sdcard/Download/pbf-status.txt 2>&1
su -c 'sh /data/adb/modules/sagit_v19_pbf/collect.sh 30' > /sdcard/Download/pbf-sampling.txt 2>&1
su -c 'cat /data/adb/modules/sagit_v19_pbf/service.log' > /sdcard/Download/pbf-service.log 2>&1
```

**发现问题请提 Issues**，写明测试包文件名和版本、p/b/f 档位、ROM/Android/内核版本、是否充电、已有调度模块、复现步骤、故障发生时间，以及预期/实际表现；附日志并说明是否能够回滚恢复。日志可能含应用名称、设备标识或个人信息，上传前请检查和隐藏。本工具只将日志保存到本机，不会自动上传。

## 参考与适配边界

- [yc9559/Uperf](https://github.com/yc9559/uperf)：参考用户态控制、按需性能释放、多模式及避免重复 boost 的设计。查阅版本 `49c7f877d6dac0e33c90f81725e0e708098051bd` 的模板与初始化脚本，记录在 `build/env/evidence/pbf-20261213/`。本实现为独立 shell 脚本，没有捆绑 Uperf 二进制、SurfaceFlinger 注入、线程绑定、触摸手势识别或逐帧场景控制。触摸 boost 由现有内核 cpu_boost 提供，不能等同于 Uperf 全功能。
- [黑鲨一代评测](https://www.notebookcheck.net/Xiaomi-Black-Shark-Smartphone-Review.317282.0.html)及[性能模式评测](https://www.androidauthority.com/xiaomi-black-shark-review-934720/)：一代使用 Snapdragon 845 / Adreno 630，具备高性能游戏模式和专门散热。小米 6 是 Snapdragon 835 / Adreno 540，参考其性能模式思路，不移植频率表、功耗预算或温控阈值，也不声称达到黑鲨性能。

## 本地验证和复现

```bash
python3 build/env/tuning/v19-pbf/tests/test_profiles.py
python3 build/env/tuning/v19-pbf/package.py --output-dir build/env/releases/v19-pbf
```

主机测试模拟 sysfs 文件与 Android 命令，检查三档顺序切换/恢复、模式别名、开机档位保持、错误设备/未开机拒绝、缺少调速器拒绝、应用中途失败回滚、不同 DTB 频率取整、共享参数接口、跨启动快照隔离、并发拒绝、CAF 尾空格回放和调速器覆盖提示。模拟文件不执行内核回调，不代替真实 sysfs 边界校验、模块安装和功耗测试。没有修改内核源码，因此本次无需重新编译内核；原 v19 二进制保持原样。

## 对应源码

本次 P/B/F 对应源码附件为 `sagit-v19-pbf-source-0.1-candidate.tar.gz`，包含完整 `module/`、主机测试、`package.py`、本说明与 MIT 许可证。三个测试包仅初始 `mode` 和模块描述中的默认档位不同，其余脚本相同。解压进入源码目录后可独立执行：

```sh
python3 tests/test_profiles.py
python3 package.py --output-dir dist
```

基础内核没有改动；其完整 GPL 源码、内置 KSU/SUSFS 源码和许可证仍为 [v19 Release 的 kernel-source-v19-final.tar.gz](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/download/v19/kernel-source-v19-final.tar.gz)，SHA-256 为 `fc1f308f287362ef50c5448c2e712e72f45a43afb5b06944f10a20347af2b426`。内核构建参数见 [v19 BUILD.md](https://github.com/lyxy-szs/sagit-kernel-susfs/blob/main/v19/BUILD.md)。P/B/F 源码归档不重复打包基础内核；两者分别下载即可获得本次交付对应源码。附件 `SHA256SUMS` 同时校验三个测试 ZIP 和 P/B/F 源码归档。
