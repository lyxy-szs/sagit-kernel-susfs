> **2026-12-12 当前版本：v19 / 4.4.302-perf #19。** [Release 下载](https://github.com/lyxy-szs/sagit-kernel-susfs/releases/tag/v19) · [v19 说明](v19/README.md) · [发布记录](v19/RELEASE_NOTES.md) · [ksud 来源](v19/KSUD.md)。用户已自行测试游戏，反馈没有问题；以下涉及 v12/v11 的内容属于历史记录。

# Agent 任务：把设备刷入 v12-thronefix 内核（4.4.302-perf + SukiSU + SUSFS v2.3.0）

> v12 相对 v11 只多一个修复：`drivers/kernelsu/throne_tracker.c` 开机扫描管理器的
> readdir/filp_open 自死锁（避免管理器显示"未检测到驱动"）。刷机流程与 v11 相同。

> 本文档是给 AI Agent 执行的操作手册。按顺序执行，遇到 STOP 条件立即停止并回报。
> 设备：小米 6（sagit），crDroid 14（Android 14），原内核 4.4.302-LK+。

---

## 0. 目标与产物

| 项 | 值 |
|---|---|
| 目标内核镜像 | `build/artifacts/boot_susfs_v12_thronefix.img` |
| 镜像大小 | 15,884,288 字节 |
| 镜像 sha256 | `2d1741cef1e2e8da8609e12a9651a5d9a3c00a42115666adab016ccfb9ede45a` |
| 回滚镜像 | `build/artifacts/boot_current_LK_20261126.img`（原始 LK+ 完整 boot 分区，64MB） |
| 回滚 sha256 | `ae0665888fa51d53438f5449d6b066a16626fa700071d7e15be9837759b8c43f` |
| 管理器 APK（仅场景 B） | `build/artifacts/userspace-backup/SukiSU_Ultra_v4.1.2.apk` |
| ksud（仅场景 B） | `build/artifacts/userspace-backup/ksud` |

工作目录：项目根目录（即包含 `build/` 的目录）。

---

## 1. 硬性安全规则（任何情况下不得违反）

1. **只允许写 `boot` 分区**（`/dev/block/by-name/boot`）。
2. **禁止** `wipe`、`format`、`mkfs`、`rm -rf /data`、`fastboot erase`、`fastboot -w` 等任何清除数据操作。
3. 禁止刷除 `boot` 以外的任何分区（recovery、system、vendor、dtbo、vbmeta、userdata 等一律不动）。
4. 每一步命令执行后必须检查退出码/输出；失败则按第 8 节处理，**不要跳过**。
5. 刷机前**必须**完成 boot 分区备份（第 3 节），备份校验不通过则 STOP。
6. 任何 sha256 不匹配一律 STOP，禁止"先刷了再说"。
7. 设备电量 < 40% 时 STOP（先充电）。
8. 刷写过程中禁止拔 USB 线、禁止手动强制断电。

---

## 2. 前置检查（全部通过才继续）

```bash
# 2.1 设备在线（应为 device，不是 recovery/offline）
adb devices

# 2.2 确认是系统已启动状态（boot_completed=1）
adb shell getprop sys.boot_completed

# 2.3 确认机型/ROM
adb shell getprop ro.product.device      # 期望 sagit
adb shell getprop ro.build.version.release  # 期望 14

# 2.4 当前内核（记录原值，写报告用）
adb shell cat /proc/version

# 2.5 电量（<40% 则 STOP 充电）
adb shell dumpsys battery | grep -E "level|status"

# 2.6 是否已有 KSU 用户态（决定场景 A/B）
adb shell "su -c 'ls -l /data/adb/ksud'"     # 有输出=场景A；报错=场景B
adb shell pm list packages | grep com.sukisu.ultra
```

记录检查结果。若 `adb devices` 为空：检查 USB、执行 `adb kill-server; adb start-server` 重试一次；仍为空 STOP。

---

## 3. 备份当前 boot 分区（必须执行）

```bash
# 3.1 备份（16MB 前缀用于快速校验，完整 64MB 用于回滚）
adb shell "su -c 'dd if=/dev/block/by-name/boot of=/sdcard/boot_backup_current.img bs=1M'"

# 3.2 拉回电脑
adb pull /sdcard/boot_backup_current.img build/artifacts/boot_backup_current_$(date +%Y%m%d).img

# 3.3 校验：大小必须是 67108864 字节
ls -l build/artifacts/boot_backup_current_*.img
sha256sum build/artifacts/boot_backup_current_*.img
```

STOP 条件：备份文件不存在、大小不等于 67,108,864 字节、或拉回后本地文件大小不一致。
（如果手机里已有可信回滚镜像 `boot_current_LK_20261126.img` 且 sha 匹配，可跳过 3.1/3.2，但仍要保留备份文件。）

---

## 4. 判定场景

| 情况 | 判定 | 需要额外操作 |
|---|---|---|
| **场景 A** | `/data/adb/ksud` 存在，且 `com.sukisu.ultra` 已安装 | 无，只刷 boot |
| **场景 B** | `/data/adb/ksud` 不存在，或没有管理器 | 刷 boot 后还需做第 7 节用户态引导 |

当前设备预计为**场景 A**（已确认 /data/adb/ksud 存在、管理器已装）。

---

## 5. 校验待刷文件

```bash
sha256sum build/artifacts/boot_susfs_v12_thronefix.img
# 必须等于 2d1741cef1e2e8da8609e12a9651a5d9a3c00a42115666adab016ccfb9ede45a
ls -l build/artifacts/boot_susfs_v12_thronefix.img
# 必须等于 15884288 字节
```

不匹配 → STOP。

---

## 6. 刷写流程（TWRP dd 方式；本机 fastboot 传大文件会卡死，禁止用 fastboot 刷 boot）

```bash
# 6.1 重启进 recovery
adb reboot recovery

# 6.2 等待 TWRP 的 adb 就绪（最多 120 秒）
#     循环执行 adb get-state，直到返回 recovery
for i in $(seq 1 30); do
  s=$(adb get-state 2>/dev/null)
  echo "wait $i: $s"
  [ "$s" = "recovery" ] && break
  sleep 4
done
# 若 120 秒仍未就绪：adb kill-server; adb start-server; 再等 60 秒；仍失败 STOP

# 6.3 推镜像（TWRP 的 adb 可能传一半掉线，必须校验）
adb push build/artifacts/boot_susfs_v12_thronefix.img /tmp/v12.img
adb shell 'ls -l /tmp/v12.img'
adb shell 'sha256sum /tmp/v12.img'
# 要求：大小 15884288，sha 与本地一致；不一致则重推（最多重试 3 次）

# 6.4 写入 boot 分区
adb shell 'dd if=/tmp/v12.img of=/dev/block/by-name/boot bs=1048576 conv=fsync'
adb shell 'sync'
# 期望输出包含 "15884288 bytes ... copied"

# 6.5 设备端重启（不要用电脑端 adb reboot，TWRP 掉线时不可靠）
adb shell 'reboot'
```

STOP 条件：6.3 校验不通过重试 3 次仍失败；6.4 输出不是完整 15884288 字节；设备无法重启。

---

## 7. 场景 B：用户态引导（仅当第 4 节判定为场景 B 时执行）

> 在刷完 boot、**尚未重启**的 TWRP 中执行。

```bash
adb push build/artifacts/userspace-backup/ksud /tmp/ksud
adb shell 'mount /data'
adb shell 'mkdir -p /data/adb'
adb shell 'cp /tmp/ksud /data/adb/ksud'
adb shell 'chmod 755 /data/adb/ksud'
adb shell 'chcon u:object_r:ksu_file:s0 /data/adb/ksud'
adb shell 'ls -lZ /data/adb/ksud'   # 确认属主 root、权限 755、标签 ksu_file
adb shell 'reboot'
```

系统启动后再安装管理器：

```bash
adb install -r build/artifacts/userspace-backup/SukiSU_Ultra_v4.1.2.apk
```

---

## 8. 验收标准（全部满足才算成功）

```bash
# 8.1 系统启动
adb shell getprop sys.boot_completed        # = 1

# 8.2 内核版本
adb shell cat /proc/version
# 必须包含 "4.4.302-perf" 和 "noi@noi-Laptop"

# 8.3 root
adb shell 'su -c id'
# 必须包含 "uid=0(root)" 和 "context=u:r:su:s0"

# 8.4 SUSFS
adb shell 'su -c "/data/adb/ksud susfs version"'   # = v2.3.0
adb shell 'su -c "/data/adb/ksud susfs status"'    # = true
adb shell 'su -c "dmesg | grep -c \"susfs is initialized\""'   # >= 1

# 8.5 挂载隐藏生效（检测工具看不到 sus mount）
adb shell 'cat /proc/self/mountinfo | grep -c "^2000"'   # 必须 = 0

# 8.6 管理器识别（截图/UI dump 任一）
adb shell 'am start -n com.sukisu.ultra/.ui.MainActivity'
adb shell 'uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; cat /sdcard/ui.xml | grep -o "text=\"[^\"]*\"" | head -20'
# 期望看到：工作中、版本 40199、SuSFS 版本 v2.3.0 (Inline Hook)

# 8.7 管理器自动识别（v12 重点）
adb shell 'su -c "dmesg | grep -E \"Searching for manager|Crowning|Search manager finished\""'
# 期望依次出现 Searching for manager(s)... -> Crowning traditional manager: com.sukisu.ultra -> Search manager finished.
# 若只停在 Searching for manager(s)... 且 ksud 进程处于 D 状态，说明死锁修复未生效。

# 8.8 无调试残留日志
adb shell 'su -c "dmesg | grep -cE \"susfs-4.4|KSUEXEC|KSUSU\""'   # 必须 = 0

# 8.9 Momo（可选，若已安装）
# 打开 io.github.vvb2060.mahoshojo：只应出现
#   "设备正在运行非原厂系统"、"已开启调试模式"
# 不应出现 "找到 Magisk"
```

任一项不满足 → 按第 9 节处理；若 8.3（root）失败且无法恢复 → 执行回滚。

---

## 9. 异常处理

| 现象 | 处理 |
|---|---|
| TWRP 里 `adb devices` 为空/掉线 | `adb kill-server; adb start-server`，等 10 秒重试；最多 3 次 |
| `adb push` 后大小/sha 不符 | 删除 `/tmp/v12.img` 重推；最多 3 次；仍失败 STOP |
| `dd` 报 "no devices/emulators found" | adb 掉线，重连后重新执行 6.4（dd 可重复执行，不会损坏） |
| 刷完卡在开机动画 >5 分钟 | 长按电源键重启一次；仍不行 → 回滚（第 10 节） |
| 刷完进 recovery/fastboot | 回滚（第 10 节）；fastboot 可用时 `fastboot oem reboot-recovery` 进 TWRP 再回滚 |
| 管理器显示"不支持/未检测到驱动" | 检查 `/data/adb/ksud` 是否存在、标签是否 `u:object_r:ksu_file:s0`；若属场景 B 未做引导，回 TWRP 补第 7 节后再启动 |
| root 失败 | 确认 `/data/adb/ksud` 存在；管理器里给 com.android.shell 授权；仍失败回滚 |

**任何情况下不要 wipe /data 来"修复"问题。**

---

## 10. 回滚流程

```bash
adb reboot recovery
# 等 recovery 就绪（同 6.2）
adb push build/artifacts/boot_current_LK_20261126.img /tmp/lk.img
adb shell 'ls -l /tmp/lk.img; sha256sum /tmp/lk.img'   # 67108864 字节
adb shell 'dd if=/tmp/lk.img of=/dev/block/by-name/boot bs=1048576 conv=fsync'
adb shell 'sync'
adb shell 'reboot'
# 启动后确认内核串变回 "4.4.302-LK+"
```

也可以刷第 3 节自己备份的 `boot_backup_current_*.img`（效果等价）。

---

## 11. 执行完成后回报格式（必须按此输出）

```markdown
## 刷机结果报告

- 设备/ROM：
- 原内核版本（刷前）：
- 备份文件与 sha256：
- 判定场景：A / B
- 刷写时间：
- 镜像 sha256 校验：通过 / 失败
- 最终内核版本（/proc/version）：
- root 验证：通过 / 失败（输出）
- SUSFS 版本/status：
- mount 隐藏（sus mount 计数）：
- 管理器显示（工作状态/版本/SUSFS 版本）：
- 调试日志残留：0 / N
- Momo 结果（若测）：
- 最终结论：成功 / 回滚 / 失败（原因）
- 附带证据：日志片段、截图路径、备份文件路径
```

---

## 12. 禁止事项（再次强调）

- ❌ 不 wipe /data、不格式化、不双清
- ❌ 不动 boot 以外的分区
- ❌ 不用 fastboot 刷 boot（本机传输会卡死）
- ❌ 不用未校验 sha256 的文件
- ❌ 不在电量 <40% 时操作
- ❌ 失败时不要"多试几个镜像"——先回滚恢复，再分析原因
