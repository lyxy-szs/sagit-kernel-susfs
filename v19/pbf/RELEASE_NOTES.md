# v19 P/B/F 0.1 — 仅测试阶段，非稳定正式版本

**P（powersave）、B（balance）、F（fast）三个版本均仅为测试阶段。尚未完成真机安装、耗电、帧率、温度和长期稳定性验证；请勿把原 v19 的开机、通话或用户游戏反馈当作 P/B/F 已验证。发现问题请提 [Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose)，附复现步骤和日志。**

本次是原 v19 内核上的 SukiSU/KernelSU 用户态调校模块，不是三个新编译的 boot 镜像。启动完成后切换至 interactive，缓解 performance 调速器持续请求高频；保留温控，空闲时允许回落。基础内核、ramdisk、DTB 和 KSU/SUSFS 未改动。

| 附件 | 用途 |
|---|---|
| `sagit-v19-pbf-p-0.1-candidate.zip` | 极致省电，接受响应/游戏性能下降 |
| `sagit-v19-pbf-b-0.1-candidate.zip` | 流畅与省电兼顾，建议从此档开始测试 |
| `sagit-v19-pbf-f-0.1-candidate.zip` | 更积极的响应与性能释放，仍保留按负载降频 |
| `sagit-v19-pbf-source-0.1-candidate.tar.gz` | 对应 P/B/F 完整脚本源码、测试、打包工具、说明及许可证 |
| `PBF-TESTING.md` | 完整安装、参数、测试、日志获取、回滚及 Issues 说明 |
| `PBF-VALIDATION.txt` | 本次发布的主机模拟测试记录，不代表真机测试 |
| `SHA256SUMS` | 所有上述附件的 SHA-256 校验 |

三个 ZIP 任选一个通过现有 SukiSU/KernelSU 管理器安装，重启后按文件名选择初始档位；使用同一模块 ID，安装后都能随时切换 p/b/f。不要把本 ZIP 当作 boot 镜像刷写。适用范围为本项目 v19 / 小米 6 sagit；其他 ROM、内核及设备未验证。

## 测试与日志

1. 安装前记录原 v19 的同场景表现，保留 ROM/内核版本及其他调度模块信息。关闭其他调度器对相同节点的控制，避免覆盖。
2. 先用 b 测试包。分别切换 p/b/f，在相同亮度、刷新率、画质、网络和充电条件下，测试桌面静置 30 秒、列表滑动/应用启动及同场景游戏 15 分钟以上；各档起始温度尽量接近。
3. 记录卡顿、温度、频率驻留和耗电变化，检查锁屏唤醒、通话、重启默认档位与 root。短时间电量百分比不作为精确功耗测量。
4. 实际调速器应为 interactive。若被 ROM 或其他模块覆盖，请附 status 和服务日志，不能将覆盖后的结果当作该档已应用。

切换和查看状态：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh b'
# b 可换为 p 或 f
su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh status'
```

故障后尽快一键采集日志，脚本会额外采样 30 秒，不会自动上传：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/bugreport.sh'
```

日志包保存至 `/sdcard/Download/`，命令会打印准确文件名。用文件管理器导出，或通过电脑执行以下命令（替换成实际输出路径）：

```sh
adb shell "su -c 'sh /data/adb/modules/sagit_v19_pbf/bugreport.sh'"
adb pull /sdcard/Download/sagit-pbf-logs-20261213-230000-12345.tar.gz .
```

日志包含状态、启动服务日志、CPU/GPU/温度/驻留采样、设备版本、dmesg、最近 2000 行 logcat 及可读的 pstore。pstore 可能属于更早启动；权限拒绝或空日志请如实说明。上传前检查并隐藏个人信息。若故障后已重启，请尽快采集并注明时间；若无法进入系统，先通过现有安全模式或 recovery 禁用本模块恢复。

在 [Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose) 写明：测试包和档位、ROM/Android/内核版本、充电状态、其他调度模块、复现步骤、故障时间、预期/实际表现、回滚是否恢复，并附日志。

## 回滚与对应源码

恢复本次启动首次应用前的参数，并禁用以后自动应用：

```sh
su -c 'sh /data/adb/modules/sagit_v19_pbf/powercfg.sh restore'
```

也可在管理器中禁用/卸载模块并重启。恢复原 performance 后可能再次持续请求高频，这是回到原配置的行为。

P/B/F 源码随本 Release 上传，并在 [仓库 v19/pbf](https://github.com/lyxy-szs/sagit-kernel-susfs/tree/main/v19/pbf) 公开。解压源码后运行 `python3 tests/test_profiles.py` 和 `python3 package.py --output-dir dist` 可重新测试、打包。

基础 v19 内核未改动；其完整内核/KSU/SUSFS 源码和许可证仍在 [v19 Release](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19) 的 `kernel-source-v19-final.tar.gz`，SHA-256 为 `fc1f308f287362ef50c5448c2e712e72f45a43afb5b06944f10a20347af2b426`。两份源码分别下载即可获得本次交付对应源码。参考项目及参数适配边界见附件 PBF-TESTING.md。
