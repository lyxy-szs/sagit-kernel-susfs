> **2026-12-13：P/B/F 三档仅为测试阶段，非稳定正式版本。** [P/B/F 测试发布](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19-pbf-test-0.1) · [测试方法、日志获取和源码说明](v19/pbf/README.md) · [问题反馈 Issues](https://github.com/lyxy-szs/sagit-kernel-susfs/issues/new/choose)。三个包为原 v19 的可切换调校模块，任选一个安装。原 v19 的验证结果不代表 P/B/F 已验证。

> **2026-12-12 当前版本：v19 / 4.4.302-perf #19。** [Release 下载](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19) · [v19 说明](v19/README.md) · [发布记录](v19/RELEASE_NOTES.md) · [ksud 来源](v19/KSUD.md)。用户已自行测试游戏，反馈没有问题；以下涉及 v12/v11 的内容属于历史记录。

========================================================================
小米 6（sagit）内核更换说明
——为什么换内核、原内核的问题、新内核的好处、如何从最初状态刷入
========================================================================

文档日期：2026-11-26
适用机型：小米 6（sagit），crDroid 14（Android 14，SDK 34）
原内核：4.4.302-LK+（第三方预编译内核，内置 KernelSU 40282 + SUSFS v2.0.0）
新内核：4.4.302-perf（自编译，基于 LineageOS msm8998 lineage-21 源码，
        内置 SukiSU Ultra 驱动 40199 + SUSFS v2.3.0，最终镜像 v12-thronefix）


------------------------------------------------------------------------
一、为什么要换内核
------------------------------------------------------------------------

原内核（LK+）可以正常开机、Root 也能用，但在长时间使用尤其是玩游戏时
存在稳定性问题；而且它是第三方预编译内核，源码不公开，出了问题只能等
作者更新，无法自己修、也无法自己加功能。

于是我们基于 LineageOS 官方公开的 msm8998 4.4.302 内核源码，自己编译了
一个内核，把 Root（SukiSU Ultra/KernelSU）和隐藏框架（SUSFS）都集成进去，
并保留原机的 /data 数据，做到"只换内核、不丢数据"。

换内核后：
  - 解决了长时间游戏时的卡死/掉帧/看门狗重启问题；
  - Root 管理器显示完整、功能全部可用；
  - SUSFS 升级到 v2.3.0 并且实际隐藏生效；
  - 源码、配置、编译方法全部掌握在自己手里，可以随时修改和重新编译。


------------------------------------------------------------------------
二、原内核（LK+ 4.4.302-LK+）的弊端
------------------------------------------------------------------------

1. 长时间游戏会卡死（最主要问题）
   实测中在游戏一段时间后出现：
     - 内核探测点（probe）出现卡顿堆积；
     - 大量进程进入 D 状态（不可中断睡眠），最多达到 60~70 个；
     - 可用内存（MemAvailable）持续下降；
     - 出现 ANR、watchdog 报警，严重时系统重启。
   这个问题在原内核上无法从根源修复，因为拿不到源码。

2. 源码不公开，无法定制
   LK+ 内核是作者预编译发布的，没有源码。不能改配置、不能打补丁、
   不能为自家模块/需求做适配，遇到 bug 只能等作者更新。

3. Root 与隐藏组件版本较旧
   原内核内置 KernelSU 驱动版本 40282，SUSFS 为 v2.0.0。
   旧版 SUSFS 有些接口已经废弃，管理器的部分 SUSFS 配置能力有限；
   旧驱动与新版管理器配合时偶有显示/功能不一致。

4. 模块挂载在对照测试中异常
   用同一套 /data 和同一批模块做对照时，LK+ 内核下 Hybrid Mount 的
   模块挂载没有真正生效（/mnt/hm_* 为空、/system 上看不到模块挂载），
   也就是说模块"显示已启用"但实际可能没起作用；新内核下模块挂载正常。

5. 无法复现和调试
   出问题时看不到内核日志、不能加打印、不能自己重编验证，只能凭现象猜。


------------------------------------------------------------------------
三、新内核（4.4.302-perf，v12-thronefix）的好处与优点
------------------------------------------------------------------------

1. 修好了长时间游戏的卡死问题
   自编译版本经过约 48.5 分钟连续游戏实测：
     - 0 次内核探测点卡顿；
     - D 状态进程不超过 8 个（原内核 60~70 个）；
     - 可用内存稳定在 1459 MB 以上；
     - 0 次 ANR、0 次 watchdog、无自动重启。

2. 源码公开、可复现、可维护
   - 源码：LineageOS android_kernel_xiaomi_msm8998，lineage-21 分支，
     commit 44640902300b82dab62a36877e89854018deadf1；
   - 工具链：AOSP clang r416183b（clang 12.0.5）+ GNU binutils 2.38；
   - 全部改动记录在项目内的状态文档里，随时可以重新编译出同样的镜像。

3. Root 管理器完整可用
   - SukiSU Ultra 管理器 v4.1.2 显示：工作中，版本 40199；
   - 钩子类型、SELinux 状态、超级用户列表、模块列表都正常；
   - 设置页"传统 su 命令支持""内核处理卸载模块"等开关全部可用
     （原内核/早期版本这里会显示 Kernel does not support this feature）。

4. SUSFS 升级到 v2.3.0，并且真正生效
   已集成并修复 4.4 移植问题，支持全部特性：
     SUS_PATH、SUS_MOUNT、SUS_KSTAT、SPOOF_UNAME、ENABLE_LOG、
     HIDE_KSU_SUSFS_SYMBOLS、SPOOF_CMDLINE_OR_BOOTCONFIG、
     OPEN_REDIRECT、SUS_MAP。
   同时修复了一个关键 bug：挂载隐藏开关的 static key 声明类型写错，
   导致隐藏不生效——修复后检测工具从 /proc 里看不到模块的 bind mount。

5. 检测结果更好
   v12 额外修复：开机识别管理器 APK 时的 readdir/filp_open 自死锁
   （v11 及更早版本在某些冷启动条件下会导致管理器"未检测到驱动"）。

   在 23 个常见环境检测 App 的对照测试中：
     - Momo 4.4.1：新内核不再出现"找到 Magisk"，
       与 LK+ 持平（只剩"非原厂系统 + 调试模式"两项，属于系统层特征）；
     - 春秋 Native Check、Native Detector、Seaurify、Ruru、
       Applist Detector、Checker、Risk Detector 等结果与 LK+ 持平；
     - 新内核没有被判"Tampered kernel"（原内核在部分版本会被判）。

6. 保留数据、模块照常工作
   - 刷写只写 boot 分区，不 wipe /data，照片/应用/模块全部保留；
   - 9~10 个 KSU 模块（Hybrid Mount、Iconify、Tricky Store 等）正常工作；
   - Hybrid Mount 模块挂载正常（原内核对照时是空的）。

7. 随时可回滚
   原 boot 分区已完整备份（64MB），想换回去只要 dd 写回即可。


------------------------------------------------------------------------
四、如何从最初状态（原内核）刷入当前内核
------------------------------------------------------------------------

【先判断你属于哪种情况】

情况 A：手机上已经有 KernelSU 用户态
  特征：/data/adb/ksud 存在，SukiSU Ultra 管理器已安装。
  → 只需要刷 boot 镜像，刷完直接可用。

情况 B：真正的"最初状态"（ROM 原版，没有任何 KernelSU 用户态）
  特征：/data/adb/ksud 不存在，没有 SukiSU Ultra 管理器。
  → 刷完内核后要额外做一步"用户态引导"：把 ksud 放进 /data/adb，
    再装管理器 APK，否则管理器会显示"未检测到 KernelSU 驱动程序"。

【需要准备的东西】

  1. 内核镜像：
       boot_susfs_v12_thronefix.img
       大小 15,884,288 字节
       sha256 2d1741cef1e2e8da8609e12a9651a5d9a3c00a42115666adab016ccfb9ede45a
  2. 情况 B 还需要：
       管理器 APK：SukiSU_Ultra_v4.1.2.apk
       ksud 文件：ksud（4.3 MB，4.1.2）
  3. 回滚用备份：boot_current_LK_20261126.img（原始 LK+ 完整 boot 分区）
  4. 手机已装 TWRP recovery（本机当前就是 TWRP）；
  5. USB 数据线 + 电脑，adb 能识别设备；
  6. 手机电量 50% 以上；
  7. 先备份 /data 里重要的东西（本流程不格式化，但刷机有风险）。

【第一次操作前先备份当前 boot 分区】

  adb shell "su -c 'dd if=/dev/block/by-name/boot of=/sdcard/boot_backup.img bs=1M'"
  adb pull /sdcard/boot_backup.img

  这一步是"后悔药"：出任何问题都能把这个文件写回 boot 分区恢复原状。

【情况 A 的刷入步骤（推荐，TWRP 方式）】

  1. 进入 recovery：
       adb reboot recovery
     等待 20~30 秒，让 TWRP 的 adb 起来。
     如果 adb 掉线，执行：
       adb kill-server
       adb start-server

  2. 把镜像推到手机并校验大小：
       adb push boot_susfs_v12_thronefix.img /tmp/v12.img
       adb shell "ls -l /tmp/v12.img"
     必须显示 15884288 字节，否则重新推。

  3. 写入 boot 分区：
       adb shell "dd if=/tmp/v12.img of=/dev/block/by-name/boot bs=1048576 conv=fsync"
       adb shell "sync"

  4. 重启（用设备端重启，比电脑端 adb reboot 稳）：
       adb shell "reboot"

  5. 启动后验证（见下面第五节）。

【情况 B 的额外步骤（用户态引导）】

  1. 按情况 A 的步骤 1~3 刷入内核（先不要重启）；
  2. 在 TWRP 里放入 ksud：
       adb push ksud /tmp/ksud
       adb shell "mount /data"
       adb shell "mkdir -p /data/adb"
       adb shell "cp /tmp/ksud /data/adb/ksud"
       adb shell "chmod 755 /data/adb/ksud"
       adb shell "chcon u:object_r:ksu_file:s0 /data/adb/ksud"
  3. 重启进入系统（adb shell "reboot"）；
  4. 系统启动后安装管理器：
       adb install -r SukiSU_Ultra_v4.1.2.apk
  5. 打开管理器，确认显示"工作中"。

【刷完第一次启动后要检查的】

  1. 内核版本：
       adb shell cat /proc/version
     应包含 4.4.302-perf。
  2. Root：
       adb shell "su -c id"
     应显示 uid=0(root)，context=u:r:su:s0。
  3. SUSFS：
       adb shell "su -c /data/adb/ksud susfs version"
     应显示 v2.3.0；susfs status 应显示 true。
  4. 管理器：
     打开 SukiSU Ultra，应显示"工作中 / 版本 40199 /
     SuSFS 版本 v2.3.0 (Inline Hook)"。
  5. Momo（可选）：
     应只有"设备正在运行非原厂系统""已开启调试模式"，
     不应出现"找到 Magisk"。

【如何回滚到原内核】

  adb reboot recovery
  adb push boot_current_LK_20261126.img /tmp/lk.img
  adb shell "dd if=/tmp/lk.img of=/dev/block/by-name/boot bs=1048576 conv=fsync"
  adb shell "sync"
  adb shell "reboot"

  如果 fastboot 模式也能用，也可以：
  fastboot flash boot boot_current_LK_20261126.img
  （本机 fastboot 传大文件容易卡死，优先用 TWRP 的 dd 方式）


------------------------------------------------------------------------
五、注意事项（务必阅读）
------------------------------------------------------------------------

1. 只写 boot 分区，绝对不要 wipe /data、不要格式化任何分区，
   否则照片、应用、模块会全部丢失。
2. 刷机前一定要先备份当前 boot 分区（本文第四节第一步）。
3. 刷之前核对镜像 sha256：
     sha256sum boot_susfs_v12_thronefix.img
   应与文档开头的值一致；对不上就重新拷贝。
4. 本镜像是为当前这台机器的 crDroid 14 + 现有 boot 分区（ramdisk/dtb）
   打包的。如果换 ROM、换 Android 版本，必须用新 ROM 的 boot 重新打包，
   不能直接刷这个镜像。
5. 电量保持在 50% 以上，刷写过程中不要拔线、不要强制关机。
6. 如果刷完进不了系统（极少见）：
     - 长按电源键强制重启；
     - 或者用 fastboot 救砖：fastboot oem reboot-recovery 回到 TWRP，
       再 dd 写回备份的 boot 镜像。
7. TWRP 里的 adb 有时会在 20~30 秒后掉线，属正常现象；
   重新 adb kill-server / adb start-server 即可，不影响已写入的数据。

------------------------------------------------------------------------
六、本次用到的文件清单（都在项目目录里）
------------------------------------------------------------------------

  build/artifacts/boot_susfs_v12_thronefix.img
      新内核镜像（v12-thronefix），15,884,288 字节
      sha256 2d1741cef1e2e8da8609e12a9651a5d9a3c00a42115666adab016ccfb9ede45a

  build/artifacts/userspace-backup/SukiSU_Ultra_v4.1.2.apk
      管理器 APK，9,944,150 字节
      sha256 b0d75e28ef40b5e143c598f34c8f579f7daa1dfdff9c03940ea7eb215dbbc917

  build/artifacts/userspace-backup/ksud
      ksud 用户态程序（4.1.2），4,329,208 字节
      sha256 8cbe35b8850bdf352a7c59cec4a2f36789f10069879a31ae9ebf3ff2505a1f39

  build/artifacts/boot_current_LK_20261126.img
      原始 LK+ 内核（完整 boot 分区备份，64MB，用于回滚）
      sha256 ae0665888fa51d53438f5449d6b066a16626fa700071d7e15be9837759b8c43f

  build/从原版到v12-刷机准备清单.md
      更详细的刷机准备清单（含场景判断、命令、验证项）

  build/状态-SUSFS移植.md
      本次内核移植与修复的完整技术记录

========================================================================
文档结束
========================================================================
