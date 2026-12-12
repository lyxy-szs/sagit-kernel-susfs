> 本文为 2026-11-30 原始交付说明。2026-12-12 用户已反馈游戏测试没有问题；最新状态与下载见 [README.md](README.md) 和 [RELEASE_NOTES.md](RELEASE_NOTES.md)。

# sagit v19：真机刷入与环境检测

2026-11-30。设备 `2ecbef56`，Android 14，小米 6。镜像在 recovery 写入 boot，读回有效内容与候选逐字节一致，实际启动内核为 `4.4.302-perf #19`。系统已启动完成并由用户解锁。`su -c id` 返回 uid=0；SukiSU Ultra 管理器显示工作中、内核 40199、管理器 v4.1.2 (40545)、SUSFS v2.3.0 (Inline Hook)、9 个模块、SELinux 强制执行。

## 已修正的启动失败

上一版 v18 因把 interactive 设为默认调速器，在启动约 0.42 秒时 panic。pstore 栈为 `msm_cpufreq_register → cpufreq_online → cpufreq_governor_interactive → mutex_lock`。本地源码的 CPU 驱动使用 subsys_initcall，interactive 默认配置使用更晚的 fs_initcall，导致调用时初始化尚未完成。这是本次实现的疏漏。

已先回到 recovery，保存失败日志，并将原来的完整 boot 分区恢复，SHA-256 与最初备份完全一致；确认原 #7 内核能开机且 root 正常后，才构建和刷入 v19。v18 目录及压缩包已标记为失败，不能继续使用。

## v19 的实际改动

- 保留手机原来的 performance 默认调速器，不改调速器初始化顺序。
- 修正 ashmem 回收扫描：按累计页数停止，而非按区间个数递减页数预算；空预算立即返回。
- 保留 hung-task 告警，关闭默认 hung-task panic。不能由此认为长期阻塞本身得到修复。
- 全部 KSU/SUSFS 配置与当前手机原配置一致；保留 SukiSU Ultra 40199 的现有源码及管理器扫描锁等历史修复。保留原 ramdisk、DTB、命令行和启动地址。

配置差异见 `config-live-to-v19.diff`，源码差异见 `ashmem-budget.patch`。构建与安装契约见工作区 `build/env/SAGIT_KERNEL_CONTRACT.md`。

## 数据、备份和证据

本次安装只写 boot；未擦除 userdata、未更换 ROM、未关闭温控，未禁用、删除或重装现有 root 模块。应用可在原用户解锁后运行。没有逐一检查用户全部文件，不能把 boot 备份当作用户数据备份。

`boot-current-backup.img` 是初始原 boot 的完整分区备份，本次已实际用它恢复过开机。`evidence/boot-verification.json` 包含候选与备份哈希、ramdisk/DTB 哈希及头结构校验。`evidence/sagit-v19-flash.txt` 包含 recovery 写入与读回结果，`evidence/afterboot.txt` 包含实际版本、root 和解锁状态。

已验证编译完成、ARM64 magic、gzip 与编译 Image 一致、内嵌配置一致、root 版本和链接的 kernelsu_init、全部 KSU 配置保留。提取实际 ashmem 扫描函数的预算/区间/GFP/锁平衡测试通过。这些检查不代替完整内核并发和硬件测试。

## 环境检测范围

检测应用使用手机现有版本与配置。未清除检测器数据、未授予额外 root、未修改隐藏模块，ADB/开发者模式保持可用。部分检测器会发现调试状态或已安装应用，部分会主动跳到管理器；需要结合截图和最终前台界面解释。检测器首页、仍在扫描、无启动界面及焦点不符均不能算作通过。

原 #7 的少量对照截图在 `evidence/baseline-apps/`，摘要在 `evidence/baseline-summary.json`。初次基线采集器的前台查询未取到焦点、UI dump 未输出 XML，因此其 FOCUS_MISMATCH 不能解释为启动失败；已按截图人工复核。v19 采集改用完整 window dump、临时 XML 文件及采集后的前台检查。最终结果与逐项截图见 `环境检测报告.md` 和 `evidence/apps/`。

## 稳定性边界

刷后已运行多个检测应用并采集内存回收状态。一分钟的 12 次采样中 MemAvailable 约 1.51–1.75 GiB，SwapFree 约 2.48→2.34 GiB，allocstall 累计计数 72→77，procs_blocked 最大为 2。采样期间系统继续响应；这些数字不是与原内核同负载的性能对比，也不能单独判定死锁。

检测中有用户态异常：crackme 和 NativeCheck 检测子进程出现 SIGSEGV，Momo 提示服务无响应，Duck 存在联网超时及提示页。见环境检测报告；本版不能标为“所有应用稳定”或“完整隐藏通过”。

未完成同一游戏场景的长时间复现、帧率/触摸延迟对比或充电器对照。因此本版通过开机/root 验证，不等于证明原先游戏死机和日常卡顿已根治。保留了原来的内存优化、Scene、快充和注入模块，它们仍会影响系统负载与环境检测。

## 复编

源码为 `build/env/src/kernel`，工具链与入口为 `build/env/build.sh`。将本目录 `config-v19` 复制到 `build/env/out/.config` 后，使用 `KBUILD_BUILD_VERSION=19 JOBS=4 bash build/env/build.sh`。入口会写共享 out/logs。打包脚本 `repack.py` 依次接收原始 boot 备份、Image.gz、输出 boot、已知本地 v15 镜像；它只在原备份有效前缀匹配已知镜像时接受完整分区残留。后续源码变动可能改变复编结果。
