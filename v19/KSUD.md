# ksud 来源与下载

本附件为本项目此前验证的 ARM64 用户态程序（SukiSU Ultra 4.1.2，历史运行记录版本 `4.1.2-2-gf39c001e`），不是上游当前 Nova 版本。文件大小 4,329,208 字节。

- 本项目原始下载链接：[v11-final / ksud](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/download/v11-final/ksud)
- 原发布说明：[v11-final](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v11-final)
- 上游原仓库：[SukiSU Ultra](https://github.com/SukiSU-Ultra/SukiSU-Ultra)（当前会重定向至 SukiSU Nova）
- 上游当前发布页：[SukiSU Nova Releases](https://github.com/SukiSU-Nova/SukiSU-Nova/releases)

SHA-256：`8cbe35b8850bdf352a7c59cec4a2f36789f10069879a31ae9ebf3ff2505a1f39`。

该文件来自本地历史 userspace-backup 备份，与上面的 v11 下载附件对应。历史管理器 APK 包含 `lib/arm64-v8a/libksud.so`，但此备份并非此次重新从 APK 提取或编译，不能将当前上游版本当作同一二进制。

`ksud` 是 KernelSU / SukiSU 的用户态组件，负责模块和开机阶段任务。本项目内核通过 Android init 在 `/data/adb/ksud` 调用它。已有配套环境通常无需手动替换；此附件不是 APK，也不是 recovery 安装包。内核驱动、管理器和 ksud 版本应配套使用。
