## macOS 14+ · Apple silicon and Intel

Download the **universal DMG** below. No Xcode, compiler or Terminal is required. The source archives are for developers.

1. Check that your adapter is an ASIX AX88179 with USB ID `0b95:1790`. Switch to Wi-Fi, eject external disks and disconnect the adapter. Deactivate an active ASIX vendor extension first.
2. Drag EtherLink to Applications and eject the image. If upgrading, remove the old driver with its matching app before replacing it.
3. Open EtherLink → **驱动管理** (Driver management) → **安装驱动** (Install driver). Approve the administrator prompt, then reconnect the adapter.

**Security:** The experimental driver runs as root. The binaries are ad-hoc signed without Apple Developer ID or notarization. Verify the SHA-256 before approving the app. See [English instructions](https://github.com/SivanCola/EtherLink#install-the-dmg) for the per-app approval steps.

## 中文安装

下载下方的 **通用 DMG**，同时支持 Apple 芯片和 Intel，不需要开发工具。

1. 核对 USB ID 为 `0b95:1790`，连接 Wi-Fi，安全推出外接盘并拔下扩展坞。如有启用 ASIX 官方驱动，先停用。升级前用旧版卸载旧驱动。
2. 将 EtherLink 拖入「应用程序」，推出镜像，再打开应用。
3. 进入「驱动管理 → 安装驱动」，授权后插回扩展坞。

实验性驱动以 root 权限运行。本版本采用临时签名，未使用 Apple Developer ID，未经 Apple 公证。请先校验文件，再按[中文说明](https://github.com/SivanCola/EtherLink/blob/main/README.zh-CN.md)单独批准应用。
