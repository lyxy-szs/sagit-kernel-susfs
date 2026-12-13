> **2026-12-13：P/B/F 三档仅为测试阶段，非稳定正式版本。** [P/B/F 测试发布](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19-pbf-test-0.1) · [测试方法、日志获取和源码说明](https://github.com/lyxy-szs/sagit-kernel-susfs/blob/main/v19/pbf/README.md) · [问题反馈 Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose)。三个包为原 v19 的可切换调校模块，任选一个安装。原 v19 的验证结果不代表 P/B/F 已验证。

# sagit v19 — 4.4.302-perf #19

面向小米 6（sagit）及本项目已验证的 Android 14 环境。本次发布使用 2026-11-30 已实机验证的原始 v19 二进制，2026-12-12 更新文档。

## 改动

- ashmem 回收扫描按累计释放页数停止，空预算立即返回。
- 保留 performance 默认调速器，避开 v18 的 interactive 初始化顺序导致的启动 panic。
- 保留 hung-task 告警，关闭默认 hung-task panic；这不代表阻塞问题已修复。
- 保留 SukiSU Ultra 40199、SUSFS v2.3.0 及原 ramdisk / DTB / 命令行。

## 已验证与限制

已在 sagit 实机验证启动、root、镜像写入校验；卡槽 1 已取得 VoLTE ACTIVE 接通证据。LK 与 v19 在卡槽 2 均曾出现 IMS 不可用，不能据此判断为 v19 独有回归。

2026-12-12 用户反馈：已自行测试游戏，没有问题。此项为用户实测结果；本次未提供游戏时长、帧率或延迟采样。

完整来电与双向声音、帧率/触摸延迟和充电器对照尚未完成；检测应用仍存在用户态异常，不能标记全部稳定或完整隐藏通过。

2026-12-11 报告的两次重启，保留日志均显示有序关机并最终执行 `Restarting system with command 'shell'`，原因为 `reboot,shell`；未发现 panic / system_server watchdog 记录。日志前段被截断，命令发起者及触发条件尚未确定。另有 `/data` 卸载超时，不应当作初始触发原因。

## 下载与安装

- `boot-sagit-v19.img`：boot 镜像，15,880,192 字节。
- `sagit-v19-release.zip`：镜像、Image.gz、配置、补丁、打包脚本和发布文档。**这是文件归档，不是 recovery 安装 ZIP，不包含 AnyKernel 安装器。**
- `kernel-source-v19-final.tar.gz`：仓库已有 v19 源码分卷合并的完整源码快照，包含内核与 SukiSU/SUSFS 源码及许可证；构建说明见 BUILD.md。
- `ksud`：此前验证的 ARM64 旧版用户态程序；原下载链接和上游地址见 `KSUD.md`。
- `BUILD.md` / `KSUD.md`：构建说明与 ksud 来源。
- `SHA256SUMS`：发布附件校验清单。

仅在确认 sagit、ROM 的 ramdisk/DTB 匹配并自行保存可恢复的 boot 备份后，将镜像写入 boot 分区。已有实机安装走 recovery 写入与回读校验；本机 fastboot 大包传输未可靠验证。不要擦除 userdata。v18 启动失败，不应使用。

启动镜像 SHA-256：`b68d619235d0fc6f5b84912ce8a97d24486df17ebf6960233a6b966e8a73b081`。

## ksud

`ksud`（KernelSU Daemon）是 SukiSU / KernelSU 的用户态组件，处理模块和启动阶段任务；本项目通过 init 在 `/data/adb/ksud` 调用它。它与管理器 APK、内核驱动分别承担不同职责。当前没有证据证明 ksud 发起上述重启。

原始 ksud 下载：[本项目 v11-final 附件](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/download/v11-final/ksud)。上游：[SukiSU Ultra 原仓库](https://github.com/SukiSU-Ultra/SukiSU-Ultra) / [当前 Nova Releases](https://github.com/SukiSU-Nova/SukiSU-Nova/releases)。本附件 SHA-256：`8cbe35b8850bdf352a7c59cec4a2f36789f10069879a31ae9ebf3ff2505a1f39`。

公开包不包含个人设备 boot 备份、截图、应用清单或原始运行日志。完整设备取证保留于本地。
