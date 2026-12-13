> **2026-12-13：P/B/F 三档仅为测试阶段，非稳定正式版本。** [P/B/F 测试发布](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19-pbf-test-0.1) · [测试方法、日志获取和源码说明](v19/pbf/README.md) · [问题反馈 Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose)。三个包为原 v19 的可切换调校模块，任选一个安装。原 v19 的验证结果不代表 P/B/F 已验证。

> **2026-12-12 当前版本：v19 / 4.4.302-perf #19。** [Release 下载](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19) · [v19 说明](v19/README.md) · [发布记录](v19/RELEASE_NOTES.md) · [ksud 来源](v19/KSUD.md)。用户已自行测试游戏，反馈没有问题；以下涉及 v12/v11 的内容属于历史记录。

# 仓库说明

> **Release 下载**：https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v12-thronefix
> （v12 修复管理器识别死锁；v11 见 https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v11-final）

本仓库记录小米 6（sagit / crDroid 14）内核替换的完整资料：

| 文件 | 内容 |
|---|---|
| [README.md](README.md) / [换内核说明.txt](换内核说明.txt) | 面向人的说明：为什么换内核、原内核弊端、新内核优点、如何从最初状态刷入 |
| [AGENT-刷入内核指令.md](AGENT-刷入内核指令.md) | 面向 AI Agent 的刷机操作手册（检查/备份/刷写/验收/回滚/异常处理） |
| [从原版到v12-刷机准备清单.md](从原版到v12-刷机准备清单.md) | 刷机准备清单与命令 |
| [状态-SUSFS移植.md](状态-SUSFS移植.md) | SUSFS v2.3.0 移植与问题修复的技术记录 |
| [检测对照-内核对比.md](检测对照-内核对比.md) | 23 个环境检测 App 在新旧内核下的对照结果 |
| [修复记录-管理器识别死锁-v12.md](修复记录-管理器识别死锁-v12.md) | **v12：throne_tracker 自死锁根因与修复** |
| [分析-卡死根因-thermal热插拔死锁.md](分析-卡死根因-thermal热插拔死锁.md) | **游戏卡死根因：thermal 热插拔 × perf × get_online_cpus 三方死锁（v13 修复方向）** |
| [SOURCE-BUILD.md](SOURCE-BUILD.md) | **内核源码来源、修改补丁、工具链、编译与打包方法** |
| [patches/](patches/) | 相对 lineage-21 的完整修改补丁（102 个文件，含 v12 throne 修复） |
| [config/](config/) | v12/v11 内核配置快照（config-susfs-v12-final.txt / config-susfs-v11-final.txt） |
| [scripts/](scripts/) | boot 镜像打包脚本（pack.sh / repack_boot.py） |
| [screenshots/](screenshots/) | 管理器与 Momo 检测截图（v11 时期，v12 界面一致） |

## 内核版本
- 新内核：`4.4.302-perf`（LineageOS msm8998 lineage-21 + SukiSU Ultra 40199 + SUSFS v2.3.0）
- 原内核：`4.4.302-LK+`
