# SUSFS v2.3.0 → SukiSU 树的移植记录（2026-11-26）

## 结论
- **编译成功**：SUSFS v2.3.0（来自 cyf112233/sagit-super-kernel 的 4.4 移植版）已并入我们的 lineage-21 + SukiSU 树
- 产物：`build/artifacts/boot_susfs_v1.img`（sha256 f328c57f514fcaba8808eff85aae18f8b59b516c70bd0c28eb51e752dd0a0f57）
- 待刷机验证（设备未连接 USB）

## 源码改动
### 新增文件（来自 v2.3.0 4.4 移植）
- fs/susfs.c（1564 行）
- include/linux/susfs.h
- include/linux/susfs_def.h

### 内核文件补丁（仅提取 SUSFS 相关 hunk，跳过 cip115 噪声）
fs/Makefile, fs/compat.c, fs/namei.c, fs/namespace.c, fs/notify/fdinfo.c, fs/open.c,
fs/pnode.h, fs/proc/{base,cmdline,fd}.c, fs/proc_namespace.c, fs/proc/task_mmu.c,
fs/readdir.c, fs/read_write.c, fs/stat.c, fs/statfs.c, fs/internal.h,
fs/notify/inotify/inotify.h, kernel/sys.c, security/selinux/avc.c

### 手工适配
- fs/namei.c: filename_lookup 去掉 static；修 SUSFS 插入语句的 C90 声明顺序
- fs/stat.c: 删除重复的旧签名 ksu_handle_stat 钩子（统一用 struct filename** 版本）
- fs/read_write.c: ksud 注入 hook 传真实 buf/count 指针
- fs/notify/inotify/inotify.h: 补 INOTIFY_USER_MASK + inotify_mark_user_mask()
- fs/internal.h: 补 filename_lookup() 导出声明
- security/selinux/avc.c: 仅移植 SUSFS 的 avc 日志相关 hunk

### SukiSU 驱动适配（drivers/kernelsu）
- Kbuild: 4.4 下排除 pkg_observer.o（fsnotify API 差异），import 两个空实现桩
- Kconfig/配置：CPU hook 模式改为 **仅 KSU_SUSFS**（关闭 KSU_MANUAL_HOOK/TRACEPOINT_HOOK，三者是互斥 choice）
- sucompat.c/h: ksu_handle_stat 统一为 struct filename** 签名；devpts 用 inode->i_security 替代 selinux_inode()
- ksud.c: 增加 DEFINE_STATIC_KEY_TRUE(ksu_is_init_rc_hook_enabled)（配合 SUSFS 版 fs/read_write.c 钩子）；
  stop_vfs_read_hook() 时同时 static_branch_disable；ksu_handle_execveat_init 去重（SUSFS 用 sucompat.c 版本）；
  提供 ksu_observer_init/exit 空桩
- supercalls.c: CMD_SUSFS_SET_{ANDROID_DATA,SDCARD}_ROOT_PATH 改为 no-op（v2.3.0 已废弃）；
  CMD_SUSFS_HIDE_SUS_MNTS_FOR_ALL_PROCS → ..._FOR_NON_SU_PROCS
- fs/susfs.c: susfs_run_sus_path_loop 改带 uid 参数（匹配旧驱动调用）；新增 susfs_reorder_mnt_id() 空实现

## 版本兼容性说明
- 管理器 SukiSU Ultra v4.1.2 内置 userspace 工具 `ksu_susfs_2.0.0`
- v2.3.0 的 SUSFS 命令编号与 v2.0.0 兼容（SHOW_VERSION=0x555e1 等一致），manager 的基本开关应可用
- 若个别开关不生效，可后续替换管理器 asset 或手工用 ksu_susfs 工具配置

## 配置
- `build/artifacts/config-susfs-v1.txt`（KSU_SUSFS 全套子开关开启，KSU_DEBUG 保留）
- 回滚：`build/artifacts/boot_newkernel_ksu_v6.img`（昨晚验证 root 正常的版本）

---

## 最终结果（2026-11-26 13:40）
- ✅ **刷机成功，root + SUSFS 全部工作**
  - 内核 `4.4.302-perf #16`（干净版，无调试打印）
  - `su -c id` → uid=0(root) context=u:r:su:s0
  - `dmesg`: `susfs is initialized! version: v2.3.0`
  - `ksud susfs status` → true；features 含全部 9 项：
    SUS_PATH / SUS_MOUNT / SUS_KSTAT / SPOOF_UNAME / ENABLE_LOG /
    HIDE_KSU_SUSFS_SYMBOLS / SPOOF_CMDLINE_OR_BOOTCONFIG / OPEN_REDIRECT / SUS_MAP
  - 10 个模块完好，系统稳定（MemAvailable 3.6GB）

- 最终镜像：`build/artifacts/boot_susfs_v2_final.img`
  sha256: `3c4ad5a7da987ff2ffc05af4d0ba0a29fc59d88ff31298ce01f3f42b03005e43`
- 回滚镜像：
  - `build/artifacts/boot_current_LK_20261126.img`（原始 LK+，sha ae0665888f）
  - `build/artifacts/boot_newkernel_ksu_v6.img`（上一版 SukiSU 无 SUSFS）

## 关键调试过程（踩坑记录）
1. Kconfig 里 `KSU_MANUAL_HOOK` / `KSU_TRACEPOINT_HOOK` / `KSU_SUSFS` 是**互斥 choice**，必须只开一个；
   同时开会造成 `ksu_handle_setuid_common`、`ksu_handle_execveat_init` 重复/缺失。
2. SUSFS 模式下 `ksu_ksud_init()` 被跳过 → 但 `on_post_fs_data()`/allowlist 走 ioctl REPORT_EVENT 路径仍正常（无需额外修）。
3. `fs/read_write.c` 的 SUSFS 钩子依赖 `struct static_key_true ksu_is_init_rc_hook_enabled`，
   驱动里补 `DEFINE_STATIC_KEY_TRUE` 并在 stop_vfs_read_hook 时 disable。
4. `pkg_observer.c` 使用新内核 fsnotify API，4.4 不兼容 → 先排除编译 + 空实现桩。
5. **核心 bug（root 失效根因）**：SUSFS 分支的 `ksu_handle_faccessat`/`ksu_handle_stat` 仍是旧用户指针签名，
   而 SUSFS 版 fs/open.c / fs/stat.c 传的是 `struct filename **`；
   导致 shell 的 PATH 搜索看不到 /system/bin/su（faccessat 钩子读到垃圾数据）。
   修复：两个钩子统一为 `struct filename **` 签名，匹配后把 `(*filename)->name` 改写成 `/system/bin/sh`。
6. 调试打印（KSUEXEC/KSUSU）已全部移除。

## 注意 / 后续
- KSU_DEBUG 仍开启（shell 自动 root 依赖它）。若以后关闭，需要在管理器里给 com.android.shell 授权。
- 管理器 SUSFS 页面使用内置 `ksu_susfs_2.0.0` 工具，命令编号与 v2.3.0 兼容，但个别新功能（v2.3 新增参数）可能不完全对应；以实测为准。
- 建议测试：Momo/Hunter 检测结果对比、王者荣耀实测、SUSFS 各开关（sus_path/sus_mount/spoof_uname）效果。

---

## 管理器显示修复（2026-11-26 14:50）
现象：SukiSU Ultra 显示「不支持 / 内核上未检测到 KernelSU 驱动程序 / 钩子类型 Unknown」，
「传统 su 命令支持」「内核处理卸载模块」显示 "Kernel does not support this feature"。

根因（4.4 + SUSFS/inline-hook 模式的移植缺口）：
1. **管理器 APK 识别（crowning）缺失**：4.4 下 pkg_observer（fsnotify）无法编译、LSM rename 钩子属于
   MANUAL_HOOK 模式未启用 → track_throne() 从不执行 → ksu_manager_uid 一直 INVALID。
   修复：on_boot_completed() 里对 SUSFS 模式补一次 track_throne(false) 开机扫描。
2. **管理器子进程被 seccomp 杀**：管理器 spawn 的 libksud.so 调 reboot syscall（arm64 #142）取 KSU fd，
   被 app 的 seccomp 过滤器 SIGSYS。修复：execve 钩子里对 manager UID 的进程 disable_seccomp；
   配合 setuid 路径原本就有的 fd 安装逻辑。
3. **特性未注册**：SUSFS 模式下 ksuinit 跳过了 ksu_setuid_hook_init()/ksu_sucompat_init() →
   kernel_umount / enhanced_security / su_compat / sulog 的 feature handler 没注册。
   修复：SUSFS 模式下也调用这两个 init（LSM 钩子仍不注册）。

验证（重启后全自动）：
- dmesg: susfs-4.4: boot scan for manager → Crowning traditional manager: com.sukisu.ultra (uid=10471)
- dmesg: feature handlers: kernel_umount(1), enhanced_security(2), su_compat(0), sulog(3)
- 管理器主页：工作中 版本 40199；SuSFS 版本 v2.3.0 (Inline Hook)
- 设置页：传统 su 命令支持=启用、内核处理卸载模块=开
- root: su -c id → uid=0(root)；/system/bin/su -c id 也可
- 超级用户列表正常显示已授权 app；模块 9 个

最终镜像：build/artifacts/boot_susfs_v5.img
sha256: a4a3b23b995824c9cdaaa88b88bf2618462e2c1780d873a9f2e990ebccf709d4

## 关于「SukiSU Ultra 可以自己修补内核」
管理器的「安装/点击修补」只适用于 GKI 内核（5.10+/6.x，LKM 模块方式，boot 分区打补丁）。
sagit 是 4.4 non-GKI，KSU 必须内置进内核（我们做的就是这个），管理器无法自己 patch 4.4 内核。

---

## v10：修好 Momo「找到 Magisk」（2026-11-26 16:30）
结论：自编译内核在 Momo 4.4.1 上**不再命中「找到 Magisk」**，与 LK+ 备份内核持平；
且我们的管理器、root、SUSFS v2.3.0 全部正常，LK+ 的模块挂载反而是坏的（/mnt/hm 空、无 /system 挂载）。

根因链：
1. LK+ 内核的 SUSFS 隐藏了 sus mount（mnt_id >= 2000000000）在 /proc/self/{mounts,mountinfo} 里的条目；
   我们的 v2.3.0 移植里 `susfs_is_hide_sus_mnts_for_non_su_procs_enabled` 默认 FALSE（DEFINE_STATIC_KEY_FALSE）。
2. 改成 DEFINE_STATIC_KEY_TRUE 后仍不生效 → 因为 `fs/proc_namespace.c` 里的 extern 声明是
   `struct static_key_false`，与定义 `struct static_key_true` **类型不匹配**，jump label 分支被编译成永远走普通路径。
3. 修正声明类型后 → shell 视角 sus mounts 从 3 条变 0 条，Momo 不再报 Magisk。

改动：
- fs/susfs.c: DEFINE_STATIC_KEY_FALSE → DEFINE_STATIC_KEY_TRUE（默认开启隐藏）
- fs/proc_namespace.c: extern 声明改为 struct static_key_true
- drivers/kernelsu/ksuinit.c: 显式 static_branch_enable + 打印状态（诊断用，可去掉）
- 镜像：build/artifacts/boot_susfs_v10_hidefix.img

---

## v11 final（2026-11-26 16:50）— 干净最终版
- 去掉全部移植调试日志（susfs-4.4 / KSUEXEC / KSUSU 共 0 条残留）
- 保留功能：SUSFS v2.3.0 全特性 + 管理器自动识别 + mount 隐藏 + feature 注册
- 验证：
  - root: su -c id → uid=0(root) context=u:r:su:s0
  - SUSFS: status=true, version=v2.3.0, dmesg "susfs is initialized"
  - mount 隐藏: shell 视角 sus mount = 0（Momo 无「找到 Magisk」）
  - 管理器: 工作中 / 版本 40199 / SuSFS v2.3.0 (Inline Hook)
  - 模块: 9 个正常，Hybrid Mount 工作
  - dmesg 无调试打印
- 镜像：build/artifacts/boot_susfs_v11_final.img
  sha256: a676a55edca4ae2d19186926fb5572b52a6403b2275ed346010a00ee4f9130ed
- 配置快照：build/artifacts/config-susfs-v11-final.txt
- 回滚：boot_current_LK_20261126.img（LK+）、boot_newkernel_ksu_v6.img（无 SUSFS）
- 截图：build/artifacts/screenshots/momo-v11-final.png、manager-v11-final.png


---

## 2026-11-27 清理说明
过期内核镜像与无效构建树（kernel-ksunext / kernel-bakasu / out-r416 / out-bakasu / out-ksunext）已清理，
当前只保留 v12-thronefix（最新）、v11 final、v10、无 SUSFS 的 v6 与原始 LK+ 备份等镜像。v12 发布见 GitHub release。


---

## v12（2026-11-27 22:40 / 11-28 00:5x 发布）— 修复管理器识别自死锁
- 现象（另一台 Mi6）：管理器"不支持/未检测到驱动"，`dmesg` 停在 `Searching for manager(s)...`，
  ksud boot-completed 卡 D；根因：`throne_tracker.c` 在 `iterate_dir` readdir 回调里
  `filp_open(base.apk)`，与目录 i_mutex 自锁（冷 dcache 时必现）。
- 修复：`my_actor` 只收集 `struct apk_candidate`，`iterate_dir` 返回后再验签/加冕。
- 验证：dmesg `Searching for manager(s)... → Found base.apk(批量) → Crowning traditional manager
  com.sukisu.ultra → Search manager finished.`，无 D 状态 ksud，root/SUSFS/mount-hide 正常。
- 镜像：`build/artifacts/boot_susfs_v12_thronefix.img`（sha256 2d1741ce…）。
- 发布：GitHub release `v12-thronefix`（含 boot 镜像、完整源码 tar、补丁、config、SHA256SUMS）。
- 未决：23:18《王者荣耀》卡死是另一个问题（msm_thermal 热插拔 + perf_retry_remove +
  get_online_cpus 三方死锁，master 侧分析中；v13b 已关闭 probe_cc core_control/hotplug 验证）。
