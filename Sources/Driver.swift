import Foundation
import SystemConfiguration
import CryptoKit
import Darwin

let base = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("Driver").path
func shellQuote(_ value:String) -> String { "'" + value.replacingOccurrences(of:"'",with:"'\\''") + "'" }
let label = "com.edimax.ax88179.driver"
let driver = "/Library/PrivilegedHelperTools/edimax_driver"
let plist = "/Library/LaunchDaemons/\(label).plist"
let logPath = "/private/var/log/edimax_driver.log"
let appVersion = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "dev"
let vendorApp = "/Applications/ASIX_USB_Device_App.app"
func vendorAvailable() -> Bool {
    guard FileManager.default.fileExists(atPath: vendorApp) else { return false }
    let requirement = #"anchor apple generic and identifier "com.asix.products" and certificate leaf[subject.OU] = "5RHFAZ9D4P""#
    return run("/usr/bin/codesign",["--verify","--deep","--strict","-R="+requirement,vendorApp]).0 == 0
}

func validPayload(_ root: String) -> Bool {
    let files = [("service.sh",scriptDigest), ("remove-service",helperDigest),
                 ("edimax_driver",binaryDigest), (label+".plist",plistDigest)]
    return files.allSatisfy { digest(root + "/" + $0.0) == $0.1 }
}

func canInstall(from url: URL) -> Bool {
    let folder = url.resolvingSymlinksInPath().deletingLastPathComponent().path
    let userApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").resolvingSymlinksInPath().path
    return folder == "/Applications" || folder == userApps
}

func run(_ file: String, _ arguments: [String]) -> (Int32, String) {
    let p = Process(), out = Pipe()
    p.executableURL = URL(fileURLWithPath: file)
    p.arguments = arguments
    p.standardOutput = out
    p.standardError = out
    p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, error.localizedDescription) }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
}

func digest(_ path: String) -> String {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return "" }
    return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func logRate(_ text: String) -> String? {
    for line in text.split(separator: "\n").reversed() {
        if let r = line.range(of: "[LINK] ") {
            let parts = line[r.upperBound...].split(separator: " ")
            guard parts.count >= 3, ["10","100","1000"].contains(parts[0]),
                  parts[1] == "Mbps", ["full-duplex","half-duplex"].contains(parts[2]) else { return nil }
            let speed = parts[0] == "1000" ? "1 Gbps" : "\(parts[0]) Mbps"
            return speed + (parts[2] == "full-duplex" ? " · 全双工" : " · 半双工")
        }
        if line.contains("Experimental AX88179") || line.contains("Driver stopped") ||
           line.contains("Waiting for AX88179") || line.contains("[+] MAC") { return nil }
    }
    return nil
}

struct Snapshot: Equatable {
    var installed = false, trusted = false, loaded = false, running = false, link = false
    var readable = false, logExists = false
    var address = "", gateway = "", rate = ""
    var pid: Int32 = 0
    var mac = ""
    var validIP: Bool { !address.isEmpty && !address.hasPrefix("169.254.") && address != "0.0.0.0" }
    var connected: Bool { running && link && validIP }
    var state: String {
        if !installed { return "未安装" }
        if !trusted { return "版本已变更" }
        if !loaded { return "已停止" }
        if !running { return "正在启动" }
        if !link { return "未连接" }
        if !validIP { return address.hasPrefix("169.254.") ? "自分配 IP" : "获取 IP 中" }
        return "已连接"
    }
    var detail: String {
        if !installed { return "未找到 Edimax 驱动" }
        if !trusted { return "文件校验失败，已锁定操作" }
        if !loaded { return "重启 Mac 后会自动启动" }
        if !running { return "等待后台服务启动" }
        if !link { return "请检查扩展坞和网线" }
        if !validIP { return "等待 DHCP 分配地址" }
        return "AX88179  ·  feth0"
    }
    static func read() -> Snapshot {
        var s = Snapshot()
        let fm = FileManager.default
        s.installed = fm.fileExists(atPath: driver) && fm.fileExists(atPath: plist)
        s.trusted = s.installed && digest(driver) == binaryDigest && digest(plist) == plistDigest
        let (rc, info) = run("/bin/launchctl", ["print","system/" + label])
        s.loaded = rc == 0
        s.running = s.loaded && info.contains("pid = ") && info.contains("state = running") && info.contains("program = " + driver)
        if s.running {
            for line in info.components(separatedBy:.newlines) {
                let value = line.trimmingCharacters(in:.whitespaces)
                if value.hasPrefix("pid = ") { s.pid = Int32(value.dropFirst(6)) ?? 0; break }
            }
            var head: UnsafeMutablePointer<ifaddrs>?
            if getifaddrs(&head) == 0, let first = head {
                defer { freeifaddrs(first) }
                for node in sequence(first:first, next:{ $0.pointee.ifa_next }) {
                    let iface = node.pointee
                    guard String(cString:iface.ifa_name) == "feth0",
                          let a = iface.ifa_addr, a.pointee.sa_family == AF_LINK else { continue }
                    let dl = UnsafeRawPointer(a).assumingMemoryBound(to:sockaddr_dl.self).pointee
                    let start = 8 + Int(dl.sdl_nlen)
                    guard dl.sdl_alen == 6, start + 6 <= Int(dl.sdl_len) else { break }
                    let bytes = UnsafeRawBufferPointer(start:UnsafeRawPointer(a).advanced(by:start), count:6)
                    let hardware = bytes.map { String(format:"%02X",$0) }.joined(separator:":")
                    if !["02:00:00:00:00:00","00:00:00:00:00:00","66:65:74:68:00:00"].contains(hardware) {
                        s.mac = hardware
                    }
                    break
                }
            }
        }
        s.logExists = fm.fileExists(atPath: logPath)
        if let f = FileHandle(forReadingAtPath: logPath) {
            defer { try? f.close() }
            s.readable = true
            if let end = try? f.seekToEnd() {
                try? f.seek(toOffset: end > 262144 ? end - 262144 : 0)
                if let data = try? f.read(upToCount: 262144) {
                    let log = String(decoding:data,as:UTF8.self)
                    s.rate = logRate(log) ?? ""
                    if let entry=log.range(of:"[+] MAC ",options:.backwards) {
                        let token=String(log[entry.upperBound...].prefix(17))
                        if token.range(of:"^([a-fA-F0-9]{2}:){5}[a-fA-F0-9]{2}$",options:.regularExpression) != nil {
                            s.mac=token.uppercased()
                        }
                    }
                }
            }
        }
        if s.running, let store = SCDynamicStoreCreate(nil, "AXEthernetMenu" as CFString,nil,nil) {
            let link = SCDynamicStoreCopyValue(store,"State:/Network/Interface/feth0/Link" as CFString) as? [String:Any]
            s.link = link?["Active"] as? Bool == true
            let ip = SCDynamicStoreCopyValue(store,"State:/Network/Interface/feth0/IPv4" as CFString) as? [String:Any]
            s.address = (ip?["Addresses"] as? [String])?.first ?? ""
            if let keys = SCDynamicStoreCopyKeyList(store,"State:/Network/Service/.*/IPv4" as CFString) as? [String] {
                for key in keys {
                    if let v = SCDynamicStoreCopyValue(store,key as CFString) as? [String:Any], v["InterfaceName"] as? String == "feth0" {
                        s.gateway = v["Router"] as? String ?? ""
                        break
                    }
                }
            }
        }
        if !s.link { s.address = ""; s.gateway = ""; s.rate = ""; s.mac = "" }
        return s
    }
}

enum Action: String, CaseIterable {
    case install = "安装驱动"
    case start = "启动驱动", stop = "停止驱动", restart = "重启驱动"
    case grant = "授权读取速率", revoke = "撤销日志读取权限", remove = "卸载并回退"
    var prompt: String {
        switch self {
        case .grant: return "允许当前账户只读 Edimax 驱动日志，用于显示实际协商速率。可在菜单中撤销。"
        case .revoke: return "撤销当前账户对 Edimax 驱动日志的读取权限。"
        case .install: return "安装内置 AX88179 驱动及开机运行的系统服务，创建虚拟以太网接口。"
        case .remove: return "移除 Edimax 驱动、虚拟接口、服务和日志。"
        default: return "有线网络请求" + rawValue + "，仅操作 Edimax AX88179 后台服务。"
        }
    }
    var command: String {
        let preamble = """
        set -eu
        export PATH=/usr/bin:/bin:/usr/sbin:/sbin
        umask 077
        cd /
        verify() {
          [ -f "$1" ] && [ ! -L "$1" ] && [ "$(stat -f %u "$1")" = 0 ] &&
          [ "$(shasum -a 256 "$1" | awk '{print $1}')" = "$2" ] || { echo '驱动文件已变化，操作已取消。' >&2; exit 1; }
        }
        """ + "\n"
        let common = preamble + """
        verify \(driver) \(binaryDigest)
        verify \(plist) \(plistDigest)
        job=system/\(label)
        """ + "\n"
        let stop = """
        if launchctl print "$job" >/dev/null 2>&1; then launchctl bootout "$job"; fi
        n=0
        while pgrep -x -u 0 edimax_driver >/dev/null; do
          n=$((n+1)); [ "$n" -le 18 ] || { echo '服务退出超时' >&2; exit 1; }; sleep 1
        done
        \(driver) --cleanup-interfaces
        """ + "\n"
        let start = """
        if ! launchctl print "$job" >/dev/null 2>&1; then launchctl bootstrap system \(plist); fi
        n=0
        until launchctl print "$job" 2>/dev/null | grep -q 'pid = ' && ifconfig feth0 >/dev/null 2>&1; do
          n=$((n+1)); [ "$n" -le 10 ] || { echo '服务尚未就绪，请刷新状态。' >&2; exit 1; }; sleep 1
        done
        """
        switch self {
        case .stop: return common + stop
        case .start: return common + start
        case .restart: return common + stop + start
        case .grant, .revoke:
            return common + """
            file=\(logPath)
            account=\(shellQuote(NSUserName()))
            [ ! -L "$file" ] && [ -f "$file" ] && [ "$(stat -f '%u:%l' "$file")" = '0:1' ] && [ "$(id -u "$account")" = \(getuid()) ] || exit 1
            chmod \(self == .grant ? "+a" : "-a") "user:$account allow read" "$file"
            """
        case .install, .remove:
            let operation = self == .install ? "install" : "remove"
            let prepare = """
            dir=/Library/PrivilegedHelperTools
            if [ ! -e "$dir" ] && [ ! -L "$dir" ]; then mkdir -m 755 "$dir"; fi
            [ -d "$dir" ] && [ ! -L "$dir" ] && [ "$(stat -f %u "$dir")" = 0 ] || exit 1
            mode=$(stat -f %Lp "$dir")
            [ "$((0$mode & 022))" = 0 ] || exit 1
            """ + "\n"
            return (self == .install ? preamble + prepare : common) + """
            if ioreg -p IOUSB | grep 'AX88179@.* matched, active' >/dev/null; then echo '请先拔下扩展坞。' >&2; exit 1; fi
            script=$(mktemp /Library/PrivilegedHelperTools/.ax-managed.XXXXXX)
            trap 'unlink "$script"' EXIT
            cp \(shellQuote(base + "/service.sh")) "$script"
            verify "$script" \(scriptDigest)
            /bin/bash "$script" \(operation) \(shellQuote(base))
            """
        }
    }
    func execute() -> String? {
        if self == .install || self == .remove {
            if self == .install {
                guard canInstall(from:Bundle.main.bundleURL) else {return "请先把 EtherLink 拖到「应用程序」，推出磁盘映像后再打开。"}
                if run("/usr/bin/systemextensionsctl",["list"]).1.components(separatedBy:.newlines).contains(where:{$0.contains("com.asix.dext.usbdevice") && $0.contains("activated enabled")}) {
                    return "请先拔下网卡，在 ASIX 官方应用点击 Deactivate，按提示重启后再安装。"
                }
            }
            let (rc, tree) = run("/usr/sbin/ioreg",["-p","IOUSB"])
            guard rc == 0 else { return "无法检查 USB 设备。" }
            if tree.contains("AX88179@") { return "请先安全推出外接磁盘，拔下扩展坞后再操作。" }
            guard validPayload(base) else { return "内置驱动文件校验失败，请重新下载完整应用。" }
        }
        let program = "on run argv\n do shell script (item 1 of argv) with administrator privileges with prompt (item 2 of argv)\nend run"
        let (code,out) = run("/usr/bin/osascript",["-e",program,command,prompt])
        if code != 0 { return out.contains("-128") ? "已取消" : String(out.suffix(280)) }
        let s = Snapshot.read()
        switch self {
        case .install: return s.trusted && s.running ? nil : "安装后校验失败，请检查驱动管理页面。"
        case .grant: return s.readable ? nil : "日志仍不可读"
        case .revoke: return s.readable ? "日志仍可读取，请核查权限" : nil
        case .start, .restart: return s.running ? nil : "服务尚未就绪"
        case .stop: return s.loaded ? "服务尚未停止" : nil
        case .remove: return s.installed || s.loaded ? "卸载未完成" : nil
        }
    }
}
