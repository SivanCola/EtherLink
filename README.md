<img src="docs/etherlink.svg" width="76" alt="EtherLink">

# EtherLink

**English** · [简体中文](README.zh-CN.md)

EtherLink is a native macOS app and an experimental user-space Ethernet driver for USB adapters and docks built around the **ASIX AX88179**. It is intended for Macs that detect the USB device but fail to create a usable Ethernet interface or obtain a DHCP lease with the vendor driver.

You get a menu bar connection indicator, a desktop dashboard, live traffic rates, DHCP and gateway diagnostics, and driver controls. The app currently uses **Simplified Chinese**. The English instructions below include the corresponding UI labels.

## Check compatibility first

- **Hardware** — one adapter with USB vendor ID `0x0b95` and product ID `0x1790`. Check both values under System Information → USB. Similar model names such as AX88179A/B do not establish compatibility.
- **System** — macOS 14 or later with a recent Xcode or Command Line Tools installation. The build targets your Mac's architecture for the app and builds a universal driver. The original hardware test used Apple silicon and macOS 27.3.1. Intel, other docks, earlier macOS versions and sleep/wake behavior need independent testing.
- **Access** — an administrator account for the driver installation and a working fallback such as Wi-Fi. The driver needs exclusive use of the USB interface and the virtual interface names `feth0` and `feth1`.

> **Before installing:** This is a locally built, ad-hoc signed project. Its driver runs as root at boot and can read and transmit Ethernet frames through BPF. Read the [driver notes](docs/Driver.md) and review the [installation script](install.sh) and [service script](Scripts/service.sh) first. Do not disable SIP or Gatekeeper. Keep your vendor installer available for recovery.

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
2. If the official ASIX app is available, select **驱动管理 → 卸载并回退到 ASIX** and confirm. For driver-only removal without the vendor app, use the command below from your checkout **before deleting EtherLink.app**.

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
