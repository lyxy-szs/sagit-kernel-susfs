# 内核源码与构建说明

## 1. 源码来源（基线）

| 项 | 内容 |
|---|---|
| 仓库 | `LineageOS/android_kernel_xiaomi_msm8998` |
| 分支 | `lineage-21` |
| 提交 | `44640902300b82dab62a36877e89854018deadf1` |
| 内核版本 | 4.4.302 |
| 设备 | Xiaomi MI 6（sagit / msm8998） |

完整修改后的源码树（约 819MB，解压后）作为 Release 附件提供：
`kernel-source-v11-final.tar.gz`
sha256 `ee41ada0af7bd8a02470398fd1fd21461e96e626eb219e863a03352c143cfe8e`

如果只需要改动部分，用补丁即可：
`patches/kernel-changes-vs-lineage21.patch`（相对上面 lineage-21 提交，共 102 个文件）
sha256 `886849a2b8f12b27cf91417b056692fa9b5b2b439633c62ebcadefeccff8af2a`

```bash
git clone https://github.com/LineageOS/android_kernel_xiaomi_msm8998 -b lineage-21
cd android_kernel_xiaomi_msm8998
git checkout 44640902300b82dab62a36877e89854018deadf1
patch -p1 < patches/kernel-changes-vs-lineage21.patch
```

## 2. 集成的组件

- **SukiSU Ultra（KernelSU 分支）**：驱动源码在 `drivers/kernelsu/`，KSU_VERSION 40199（对应 v4.1.0），
  与 SukiSU Ultra 管理器 v4.1.2 配合使用；采用内置驱动（built-in）+ 手工钩子方式。
- **SUSFS v2.3.0**：`fs/susfs.c`、`include/linux/susfs.h`、`include/linux/susfs_def.h`，
  来自 cyf112233/sagit-super-kernel 的 4.4 移植版；并修复了 4.4 移植中的多个问题
  （详见 `状态-SUSFS移植.md`）。
- **内核侧钩子**：`fs/exec.c`、`fs/open.c`、`fs/stat.c`、`fs/read_write.c`、`kernel/reboot.c`、
  `kernel/sys.c`、`drivers/input/input.c`、`security/selinux/avc.c`、`fs/*`（SUSFS 相关补丁）。
- **配置**：`config/config-susfs-v11-final.txt`（SUSFS 全套开关开启、KSU=y、KSU_DEBUG 关闭）。

## 3. 工具链

| 工具 | 版本 |
|---|---|
| clang | AOSP clang r416183b（clang 12.0.5） |
| binutils | GNU binutils 2.38，前缀 `aarch64-linux-gnu-` |
| 32 位 vDSO 交叉 | `arm-linux-gnueabi-` |
| host 编译器 | gcc / g++ |

> AOSP clang 可从 https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/ 获取。

## 4. 构建命令

```bash
# 1) 解压源码
tar xzf kernel-source-v11-final.tar.gz     # 得到 ./kernel

# 2) 放置配置
mkdir -p out
cp config/config-susfs-v11-final.txt out/.config

# 3) 编译（在源码根目录执行；假设 aarch64-linux-gnu- 在 PATH 中）
cd kernel
make -j20 O=../out ARCH=arm64 \
  CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-gnu- \
  CROSS_COMPILE_ARM32=arm-linux-gnueabi- \
  HOSTCC=gcc HOSTCXX=g++ \
  KCFLAGS='-Wno-error -Wno-declaration-after-statement' \
  Image.gz-dtb
```

产物：`out/arch/arm64/boot/Image.gz-dtb`

## 5. 打包 boot.img

本机 crDroid 14 的 boot 分区是 header v0、kernel = `Image.gz-dtb`、ramdisk 1,689,844 字节。
打包时需要**原厂 boot.img**（提供 ramdisk / cmdline / 3 个 appended dtb）：

```bash
BOOT_BACKUP=/path/to/original_boot.img \
  bash scripts/pack.sh out/arch/arm64/boot/Image.gz out/boot.img
```

`scripts/pack.sh` 会：
1. 从原厂 boot.img 里取出 ramdisk 和 dtb 段；
2. 把新内核 `Image.gz` 与原厂 dtb 拼接；
3. 用 `scripts/repack_boot.py` 重打包并做完整性校验（ramdisk/dtb/cmdline 与原来一致）。

## 6. 版本校验（v11 final）

| 项 | 值 |
|---|---|
| 内核串 | `4.4.302-perf` |
| KSU 驱动 | 40199 |
| SUSFS | v2.3.0 (Inline Hook) |
| boot 镜像 sha256 | `a676a55edca4ae2d19186926fb5572b52a6403b2275ed346010a00ee4f9130ed` |
| boot 镜像大小 | 15,884,288 字节 |

验证项（刷入后）：

- `su -c id` → `uid=0(root)`，context `u:r:su:s0`；
- `ksud susfs status` → `true`，`susfs version` → `v2.3.0`；
- shell 视角 `/proc/self/mountinfo` 中 sus mount 计数 = 0；
- 管理器显示「工作中 / 版本 40199 / SuSFS v2.3.0」；
- Momo：仅「非原厂系统 + 调试模式」，无「找到 Magisk」。

## 7. 免责声明

内核与 Root 修改有风险：刷机前请备份 boot 分区与 /data 重要数据，先在小范围验证。
本仓库提供的改动按原样提供，不保证适用于其他 ROM/机型。
