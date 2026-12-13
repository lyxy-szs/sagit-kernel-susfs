> **2026-12-13：P/B/F 三档仅为测试阶段，非稳定正式版本。** [P/B/F 测试发布](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19-pbf-test-0.1) · [测试方法、日志获取和源码说明](https://github.com/lyxy-szs/sagit-kernel-susfs/blob/main/v19/pbf/README.md) · [问题反馈 Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose)。三个包为原 v19 的可切换调校模块，任选一个安装。原 v19 的验证结果不代表 P/B/F 已验证。

# v19：小米 6（sagit）4.4.302-perf #19

2026-11-30 构建并真机刷入验证。本目录是 v19 的完整源码包与已编译 boot 镜像。

## 文件

| 文件 | 大小 | 说明 |
|---|---:|---|
| `boot-sagit-v19.img` | 15,880,192 B | 已编译并刷入验证的 boot 镜像（含内核 + 原 ramdisk/DTB） |
| `kernel-source-v19-final.tar.gz.part00` | 94,371,840 B | 源码包分卷 0/2 |
| `kernel-source-v19-final.tar.gz.part01` | 61,894,314 B | 源码包分卷 1/2 |
| `config-v19` | 131,296 B | 构建用内核配置（与构建输出 `.config` 逐字节一致） |
| `ashmem-budget.patch` | 570 B | v19 的 ashmem 回收预算修正 |
| `README-v19-original.md` | 4,973 B | 原始交付说明 |
| `环境检测报告.md` | 9,499 B | 真机环境检测记录 |
| `SHA256SUMS.txt` | — | 上述文件的 SHA-256 |

源码包因单文件超过 GitHub 100 MB 限制而分成两卷。合并后：

```bash
cat kernel-source-v19-final.tar.gz.part00 \
    kernel-source-v19-final.tar.gz.part01 \
    > kernel-source-v19-final.tar.gz
# 合并后大小 156,266,154 B
# sha256 fc1f308f287362ef50c5448c2e712e72f45a43afb5b06944f10a20347af2b426
tar xzf kernel-source-v19-final.tar.gz   # 得到 ./kernel
```

## 来源与构建

- 基线：`LineageOS/android_kernel_xiaomi_msm8998`，`lineage-21`，commit `44640902300b82dab62a36877e89854018deadf1`，内核 4.4.302。
- 工具链：AOSP clang r416183b（clang 12.0.5）+ GNU binutils 2.38；32 位 vDSO 用 `arm-linux-gnueabi-`。
- 构建入口与命令见仓库根目录 `SOURCE-BUILD.md`；本目录源码树是构建 #19 时使用的同一棵树（构建完成后没有源文件再被修改，构建输出 `.config` 与 `config-v19` 逐字节相同）。
- 源码包是完整树（顶层 `kernel/`），不是补丁；补丁仅作为 v19 改动的可读记录。

## v19 改了什么

1. **ashmem 回收预算修正**（`ashmem-budget.patch`）：原实现按区间个数递减 `nr_to_scan`，与 `count_objects` 的页数单位不一致，可能过量回收并长时间持锁；改为按累计释放页数达到预算即停止，空预算立即返回。
2. **保留 hung-task 告警，关闭默认 hung-task panic**（`config-v19` 中 `CONFIG_BOOTPARAM_HUNG_TASK_PANIC` 关闭）。这不等于长期阻塞已被修复。
3. **保留设备原来的 `performance` 默认调速器**，不改调速器初始化顺序。v18 曾因把 `interactive` 设为默认，在启动约 0.42 秒时 `msm_cpufreq_register → cpufreq_online → cpufreq_governor_interactive` panic；v18 已标记失败，不要使用。
4. 保留 SukiSU Ultra 驱动 40199、SUSFS v2.3.0、原 ramdisk/DTB/命令行/启动地址，以及此前的管理器扫描锁修复。

## 真机验证（摘要）

- 实际启动内核：`4.4.302-perf #19`，`sys.boot_completed=1`。
- `su -c id`：`uid=0(root)`，context `u:r:su:s0`。
- SukiSU Ultra 管理器：工作中，内核 40199，管理器 v4.1.2 (40545)，SUSFS v2.3.0 (Inline Hook)，SELinux 强制执行。
- 只写 boot 分区；未擦除 userdata、未更换 ROM、未关闭温控、未重装/删除现有模块。
- 刷入前保存完整 boot 备份，写后读回与候选逐字节一致；`evidence/boot-verification.json` 记录候选/备份/ramdisk/DTB 哈希。

## 边界（不要当成已证明的事）

- 2026-12-12 用户反馈：已自行测试游戏，没有问题。此项为用户实测结果；本次未提供游戏时长、帧率或延迟采样。 帧率/触摸延迟和充电器对照尚未完成。
- 环境检测不是“完整隐藏通过”：检测中出现过用户态异常（crackme、NativeCheck 检测子进程 SIGSEGV；Momo 服务无响应；Duck 联网超时/提示页），详见 `环境检测报告.md`。
- 开机/root/SUSFS 通过不等于所有应用稳定；检测结果受现有模块、Scene、调试状态影响。
- 刷 boot 有风险；请先备份完整 boot 分区，并确认机型为 sagit、Android 14、当前 boot 与备份哈希一致。

## 许可

内核源码遵循其原始许可证（GPL-2.0）；SukiSU/SUSFS 等组件遵循各自上游许可证。

## v19 Release 更新（2026-12-12）

[下载 v19 Release](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19)。发布沿用原 v19 镜像，未重新编译。已补充用户游戏测试结果、卡槽 1 VoLTE 接通结果与两次重启的排查边界，详见 [RELEASE_NOTES.md](RELEASE_NOTES.md)。

[ksud 来源与原始下载链接](KSUD.md)：Release 附带此前验证的 ARM64 旧版；它与上游当前 Nova 版本应区分。`sagit-v19-release.zip` 是文件归档，不是可直接刷入的 recovery 安装 ZIP。
