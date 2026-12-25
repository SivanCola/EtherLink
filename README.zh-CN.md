<img src="docs/etherlink.svg" width="76" alt="EtherLink">

# EtherLink

[English](README.md) · **简体中文**

EtherLink 是一款原生 macOS 有线网络管理应用，附带适用于 **ASIX AX88179** USB 网卡和扩展坞的实验性用户空间驱动。适合系统可以识别 USB 设备，但使用厂商驱动时没有可用网口，或一直无法获得 DHCP 租约的情况。

通过菜单栏和桌面窗口，可以查看网口状态、实时上下行速度、IP、网关、MAC 地址和物理协商速率，也可以诊断网络或管理驱动。应用界面目前为简体中文。

**[下载最新版通用 DMG](https://github.com/SivanCola/EtherLink/releases/latest)** · [从 DMG 安装](#从-dmg-安装) · [从源码安装](#从源码安装)

## 安装前检查

- **硬件**：仅支持单个 USB 厂商 ID 为 `0x0b95`、产品 ID 为 `0x1790` 的设备。在「系统信息 → USB」中核对这两个值。名称相近的 AX88179A、AX88179B 不一定适用。
- **系统**：macOS 14 或更高版本。同一个 DMG 内的应用、驱动和清理工具都包含 Apple 芯片（arm64）与 Intel（x86_64）版本。安装 DMG 无需 Xcode 或命令行开发工具。原始网卡实测环境为 Apple 芯片和 macOS 27.3.1，Intel 启动验证不代表所有扩展坞均已实测。
- **权限**：安装驱动需要管理员权限。请准备可用的 Wi-Fi 等备用网络。驱动需要独占 USB 接口，并使用 `feth0` 和 `feth1` 两个虚拟接口。

> **请先阅读**：实验性驱动以 root 身份开机启动，能通过 BPF 读写以太网数据帧。安装前请查看[驱动说明](docs/Driver.md)和[系统服务脚本](Scripts/service.sh)。发布包采用临时签名，没有 Apple Developer ID 证书，未经 Apple 公证。请保留厂商安装包，以便回退。

## 从 DMG 安装

1. 打开 [GitHub Releases](https://github.com/SivanCola/EtherLink/releases/latest)，在 Assets 下下载 **.dmg** 和同名的 **.dmg.sha256**。不要选源码压缩包。建议先核对 SHA-256，下面的终端命令包含校验步骤。
2. 临时连上 Wi-Fi，安全推出外接盘，拔下 USB 网卡或扩展坞。如果 ASIX 官方驱动已启用，请在 **ASIX_USB_Device_App** 中选择 **Deactivate** 并按提示重启。**升级用户**请先用旧应用卸载配套驱动，然后退出旧应用并移到废纸篓。不同构建的驱动校验值可能不同。
3. 在访达中双击 DMG，将 **EtherLink.app** 拖到 **Applications（应用程序）**，推出镜像，从「应用程序」打开 EtherLink。请勿直接在磁盘映像内安装驱动。
4. **首次打开提示无法验证开发者时**，先关闭该提示。仅在确认来源可信后，前往「系统设置 → 隐私与安全性」，向下滚动到「安全性」，找到 EtherLink 对应的「仍要打开」，按提示验证身份并确认「打开」。此选项通常在尝试启动后出现。若校验失败、系统报告恶意软件或文件已损坏，请停止安装。无需关闭 Gatekeeper 或 SIP。[Apple 官方说明](https://support.apple.com/zh-cn/102445)。
5. 在「驱动管理」中点击「安装驱动」，确认并完成管理员授权。成功后插回扩展坞，在「网络概览」检查地址并运行「网络诊断」。请保留应用以便卸载。

### 可选的终端安装命令

以下命令假设 v1.2.0 的两个文件均在「下载」目录。其他版本请替换文件名中的版本号。整段复制执行即可校验下载、只读挂载、检查应用完整性并复制到个人「应用程序」目录，不会覆盖已有安装。无需编译，首次批准和驱动安装仍按上面第 4、5 步完成。

```sh
/bin/bash <<'INSTALL'
set -euo pipefail
cd "$HOME/Downloads"
image="EtherLink-1.2.0-macOS-universal.dmg"
shasum -a 256 -c "$image.sha256"
hdiutil verify "$image"
dir=$(mktemp -d)
hdiutil attach -readonly -nobrowse -mountpoint "$dir" "$image"
trap 'hdiutil detach "$dir" && rmdir "$dir"' EXIT
codesign --verify --deep --strict --all-architectures "$dir/EtherLink.app"
target="$HOME/Applications/EtherLink.app"
[[ ! -e "$target" && ! -L "$target" && ! -e /Applications/EtherLink.app ]] || { echo 'EtherLink already exists'; exit 1; }
mkdir -p "$HOME/Applications"
ditto "$dir/EtherLink.app" "$target"
open "$target"
INSTALL
```

校验值能帮助发现下载损坏或文件变更，不能认证发布者身份。请确认仓库来源。公司管理的 Mac 如果不允许单独批准应用，请联系管理员。

## 从源码安装

1. 保存工作、连接 Wi-Fi，安全推出扩展坞上的外接磁盘。**拔下 USB 网卡或扩展坞，安装期间不要插回。**
2. 若正在使用 ASIX 官方驱动，打开 **ASIX_USB_Device_App**，点击 **Deactivate**，授权后按提示重启，保留官方应用。如果已安装这个驱动的其他版本，请先使用原版本的卸载流程。
3. 打开终端，运行 `xcode-select -p`。若提示缺少工具，执行 `xcode-select --install`，等待安装完成。
4. 以普通用户依次执行以下命令。脚本会在本地编译应用和驱动，仅在安装系统驱动时申请管理员权限。

```sh
git clone https://github.com/SivanCola/EtherLink.git
cd EtherLink
bash install.sh
```

5. 插回带网线的扩展坞。如果窗口没有自动打开，请从 `~/Applications` 启动 **EtherLink**。在「网络概览」检查 IPv4 地址和网关。需要显示物理协商速率时，可授权当前账户只读驱动日志。

安装脚本不会覆盖已有应用或驱动。安装后请保留应用包，其中包含匹配当前构建的卸载工具。仅编译应用不会安装或启动系统驱动。

## 验证与日常使用

```sh
launchctl print system/com.edimax.ax88179.driver
ifconfig feth0
ipconfig getifaddr feth0
ipconfig getoption feth0 router
```

如果得到 `169.254.x.x` 这样的自分配地址，请检查驱动冲突、网线、上游 DHCP 和网络准入。虚拟网口可能显示 10 Gbps，请以应用读取的物理协商速率为准。

| 入口 | 功能 |
| --- | --- |
| 菜单栏图标 | 显示连接状态，点击展开快捷面板，可复制地址、打开桌面窗口。 |
| 网络概览 | 窗口可见时每秒读取本机网卡计数，绘制最近 60 秒的上下行曲线，不会主动下载测速。 |
| 网络诊断 | 检查 DHCP 租约，通过有线网口向网关发送 5 次 Ping，再按系统路由访问 `https://www.apple.com.cn/`。网页请求可能经过 VPN 或 Wi-Fi。 |
| 驱动管理 | 查看运行时长、文件校验状态，重启或回退驱动。重启会短暂断网。 |
| 偏好设置 | 控制登录启动、菜单栏图标、Dock 显示方式和日志权限。退出应用不会中断有线网络。 |

需要临时停止时，按住 **Option** 点击**菜单栏快捷面板**的齿轮，选择「临时停止驱动」并确认。点击「启动驱动」可恢复，重新开机也会自动加载已安装的服务。

## 卸载或恢复官方驱动

1. 连接 Wi-Fi，安全推出外接盘，拔下扩展坞。
2. 选择「驱动管理 → 卸载并回退到 ASIX」并确认。即使没有官方应用，也能卸载第三方驱动。若检测到签名有效的 ASIX 官方应用，可选择打开它并重新激活。对于安装到 `~/Applications` 的源码版本，也可在删除 EtherLink.app 前，从项目目录执行以下命令。

```sh
bash install.sh --remove-driver
```

3. 如不再使用管理工具，请关闭登录启动、退出应用，再把 `~/Applications/EtherLink.app` 移到废纸篓。若需恢复 ASIX，打开官方应用点击 **Activate**，批准扩展并重启，登录后插回扩展坞。原来的联网问题可能再次出现。

## 仅构建和测试

```sh
bash build.sh
bash test.sh
```

构建产物位于 `out/EtherLink.app`。测试包含安装文件核对、模拟管理操作、图标状态、流量计算、USB 数据帧和隔离网络配置。不会安装系统服务，也不能代替真实硬件吞吐量测试。

## 来源

驱动基于 [osxdoc/Edimax_EU-4308_macos v0.1.3](https://github.com/osxdoc/Edimax_EU-4308_macos/tree/7f01a0f4ced672dd51ae35522b790e2c85a80c42) 修改，保留[原项目 MIT 许可和版权声明](Driver/LICENSE)。EtherLink 为独立项目。
