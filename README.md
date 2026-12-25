<img src="docs/etherlink.svg" width="76" alt="EtherLink">

# EtherLink

**English** · [简体中文](README.zh-CN.md)

EtherLink is a native macOS app and an experimental user-space Ethernet driver for USB adapters and docks built around the **ASIX AX88179**. It is intended for Macs that detect the USB device but fail to create a usable Ethernet interface or obtain a DHCP lease with the vendor driver.

You get a menu bar connection indicator, a desktop dashboard, live traffic rates, DHCP and gateway diagnostics, and driver controls. The app currently uses **Simplified Chinese**. The English instructions below include the corresponding UI labels.

**[Download the latest universal DMG](https://github.com/SivanCola/EtherLink/releases/latest)** · [Install the DMG](#install-the-dmg) · [Build from source](#install-from-source)

## Check compatibility first

- **Hardware** — one adapter with USB vendor ID `0x0b95` and product ID `0x1790`. Check both values under System Information → USB. Similar model names such as AX88179A/B do not establish compatibility.
- **System** — macOS 14 or later. One universal DMG contains the app, driver and cleanup helper for both Apple silicon (arm64) and Intel (x86_64). No developer tools are needed for the DMG. The original adapter test used Apple silicon and macOS 27.3.1. Building and launching on Intel does not confirm hardware compatibility with every dock.
- **Access** — an administrator account for the driver installation and a working fallback such as Wi-Fi. The driver needs exclusive use of the USB interface and the virtual interface names `feth0` and `feth1`.

> **Before installing:** This experimental driver runs as root at boot and can read and transmit Ethernet frames through BPF. Read the [driver notes](docs/Driver.md) and [service script](Scripts/service.sh). The release is ad-hoc signed, without an Apple Developer ID or Apple notarization. Keep your vendor installer available for recovery.

## Install the DMG

1. On [GitHub Releases](https://github.com/SivanCola/EtherLink/releases/latest), download the **.dmg** and matching **.dmg.sha256** under Assets. The source archives are for developers. Check the digest before opening the app. The optional commands below include this check.
2. Use Wi-Fi temporarily, safely eject any disks attached to the dock and unplug the USB adapter or dock. If the ASIX vendor driver is enabled, open **ASIX_USB_Device_App**, select **Deactivate** and restart if prompted. **Upgrading?** Use your previous app to remove its matching driver before replacing the app. Quit the old app and move it to the Trash. Different builds may have different driver hashes.
3. Open the DMG in Finder. Drag **EtherLink.app** onto **Applications**, eject the disk image and launch EtherLink from Applications. Do not run the installer from the mounted image.
4. If macOS cannot verify the developer, close that warning. Only if you trust the release, open **System Settings → Privacy & Security**, scroll to **Security**, choose **Open Anyway** for EtherLink and confirm **Open**. The option appears after an attempted launch. If macOS reports malware or damage, or the checksum fails, stop. Do not disable Gatekeeper or SIP. [Apple's instructions](https://support.apple.com/en-us/102445).
5. In **驱动管理** (Driver management), choose **安装驱动** (Install driver), confirm and authorize the system service. Reconnect the adapter after installation. Check **网络概览** for a valid address and run **网络诊断**. Keep the app for removal.

### Optional Terminal installation without Xcode

The commands below assume both v1.2.0 files are in Downloads. Change the version for other releases. They verify the digest, mount the DMG read-only, check its contents and copy the app to your user Applications folder without overwriting an existing installation. The final approval and driver installation still use steps 4–5 above.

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

These checks detect a damaged download or changes to the bundle. They do not authenticate the publisher. Only use files from the intended repository. If your Mac is managed and the per-app approval is unavailable, contact your administrator.

## Install from source

1. Save your work, connect to Wi-Fi and safely eject any disks attached to the dock. **Unplug the USB adapter or dock** and leave it disconnected during installation.
2. If the official ASIX driver is active, open **ASIX_USB_Device_App**, select **Deactivate**, approve the change and restart as requested. Keep the app installed. If another build of this driver is already installed, use its original removal procedure before switching builds.
3. Run `xcode-select -p` in Terminal. If the tools are missing, run `xcode-select --install` and wait for installation to finish.
4. Run the following commands as your usual user. The script builds the app and the driver locally. Only the system driver step requests administrator access.

```sh
git clone https://github.com/SivanCola/EtherLink.git
cd EtherLink
bash install.sh
```

5. Reconnect the dock with the Ethernet cable attached. Open **EtherLink** in `~/Applications` if it is not already open. In **网络概览** (Overview), look for a valid IPv4 address and gateway. If prompted, you may grant read access to the driver log to display the physical link speed.

The installer refuses to overwrite an existing app or driver. Keep the app bundle intact. It contains the matching removal tools. Building the app alone does not install or start the driver.

## Verify and use

```sh
launchctl print system/com.edimax.ax88179.driver
ifconfig feth0
ipconfig getifaddr feth0
ipconfig getoption feth0 router
```

A self-assigned `169.254.x.x` address is not a valid DHCP lease for a routed network. If there is no lease, check for a competing driver, the cable, and DHCP or access controls on the network. The virtual interface may report 10 Gbps. Use the dashboard's negotiated rate for the physical link.

| Control | What it does |
| --- | --- |
| Menu bar icon | Shows connection state. Click to view or copy the address and open the main window. |
| 网络概览 · Overview | Samples local interface counters once per second while the window is visible. The 60-second chart generates no test downloads. |
| 网络诊断 · Diagnostics | Checks the lease, sends five pings to the wired gateway and requests `https://www.apple.com.cn/` over the system route. A VPN or Wi-Fi may carry the web request. |
| 驱动管理 · Driver | Shows runtime and file verification. Restart briefly interrupts the wired connection. |
| 偏好设置 · Preferences | Controls login startup, menu bar visibility, Dock behavior and log access. Quitting the app leaves Ethernet running. |

To temporarily stop the driver, hold **Option** while clicking the gear in the **menu bar popover**, choose **临时停止驱动** and confirm. Use **启动驱动** to resume. A normal reboot also starts the installed service.

## Uninstall or return to ASIX

1. Connect to Wi-Fi, eject external disks and unplug the dock.
2. Select **驱动管理 → 卸载并回退到 ASIX** and confirm. Removal works even without the vendor app. If a verified ASIX app is present, you can open it to reactivate the original driver. For a source installation in `~/Applications`, you can alternatively run the following command from your checkout **before deleting EtherLink.app**.

```sh
bash install.sh --remove-driver
```

3. Disable login startup, quit EtherLink and move `~/Applications/EtherLink.app` to the Trash if you no longer need it. To use ASIX again, select **Activate** in its app, approve the extension, restart and reconnect the dock. This may restore the original connectivity problem.

## Build and test without installing

```sh
bash build.sh
bash test.sh
```

The build produces `out/EtherLink.app`. Tests check packaged files, simulated management actions, icon states, traffic calculations, USB framing and isolated network preferences. They do not install a system service or certify real hardware throughput.

## Credits

The modified driver is based on [osxdoc/Edimax_EU-4308_macos v0.1.3](https://github.com/osxdoc/Edimax_EU-4308_macos/tree/7f01a0f4ced672dd51ae35522b790e2c85a80c42). Its [MIT license](Driver/LICENSE) and copyright notice are included. EtherLink is an independent project.
