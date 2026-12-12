# v19 源码与复编说明

`kernel-source-v19-final.tar.gz` 由仓库已有 v19 源码分卷合并得到（SHA-256 `fc1f308f287362ef50c5448c2e712e72f45a43afb5b06944f10a20347af2b426`），顶层目录为 `kernel/`，包含符号链接，内核和 SukiSU 的许可证随源码保留。基线为工作区 v11 源码归档，追加本地历史修复与 v19 ashmem 修改；并非未经修改的 LineageOS 上游树。该源码树继承早期归档中已移除 nouveau 的状态。

编译器采用 AOSP clang r416183b / clang 12.0.5，交叉 binutils 2.38，前缀 `aarch64-linux-gnu-` 与 `arm-linux-gnueabi-`。工具链未包含在源码归档中，应自行准备上述工具，并确保 clang 的 assembler 路径和运行库可用。

发布配置为 `config-v19`，构建目标 `Image.gz`。在解压后的源码目录中，可参考原构建参数：

```bash
mkdir -p ../out
cp ../config-v19 ../out/.config
export KBUILD_BUILD_VERSION=19
make O="$PWD/../out" ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi- HOSTCC=gcc HOSTCXX=g++ olddefconfig
make O="$PWD/../out" ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi- HOSTCC=gcc HOSTCXX=g++ -j4 KCFLAGS='-Wno-error -Wno-declaration-after-statement' Image.gz
```

仓库的 SOURCE-BUILD.md 及 v19 说明保留构建参数，发布包中的配置与打包脚本供复编参考。此次未重新编译，未验证上述独立环境命令；编译时间、主机名与工具链差异也可能改变二进制哈希。

`repack.py` 是原项目的 boot header v0 打包器，需要 4 个参数：设备完整原 boot 备份、Image.gz、输出路径、已信任的原 boot 有效前缀镜像。它要求基线前缀逐字节匹配，并保留 ramdisk、DTB 和其他头字段。两份设备基线文件未公开，应自行提供与目标 ROM 匹配的可信文件。不要拿其他设备或不匹配 ROM 的 boot 作为基线。

本次发布保留原始 v19 二进制，验证范围和已知限制见 RELEASE_NOTES.md。
