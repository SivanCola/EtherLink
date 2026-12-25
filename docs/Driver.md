# Driver notes · 驱动说明

EtherLink includes a modified copy of [osxdoc/Edimax_EU-4308_macos v0.1.3](https://github.com/osxdoc/Edimax_EU-4308_macos/tree/7f01a0f4ced672dd51ae35522b790e2c85a80c42). The upstream MIT notice is preserved in Driver/LICENSE and copied into the application. Changes claim the USB interface before PHY writes and use the service name AX88179 (Edimax). EtherLink supplies its own installer, cleanup helper and UI.

The driver targets one USB device with ID 0b95:1790. A root LaunchDaemon bridges USB Ethernet frames to the feth0/feth1 pair using BPF. The process can read and write Ethernet traffic. Logs include the MAC address, link changes and packet statistics. SystemConfiguration manages the DHCP service. Never run both drivers against the same adapter.

- Job — com.edimax.ax88179.driver in /Library/LaunchDaemons
- Executable — /Library/PrivilegedHelperTools/edimax_driver
- PID and interface ownership — /var/run/edimax_driver.pid
- Driver log — /var/log/edimax_driver.log

If recovery refuses to delete interfaces after a crash, check their ownership. Restart with the adapter unplugged if necessary. Do not delete unrelated interfaces or reset macOS network preferences.

## 中文

驱动基于上方 MIT 授权项目，修改了 USB 接口占用检查与服务名称。驱动以 root 身份运行，经 BPF 和一对虚拟网口转发数据，能读写网卡流量。日志包含 MAC、链路状态和统计信息。请勿与官方扩展同时接管同一网卡。

回退前请连接 Wi-Fi，推出扩展坞上的磁盘，拔下扩展坞，再使用「驱动管理」中的回退操作。保留官方应用以便重新激活。若崩溃后无法确定接口归属，请先检查或在断开扩展坞的情况下重启，不要手动删除其他接口。
