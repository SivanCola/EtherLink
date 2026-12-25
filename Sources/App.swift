import AppKit
import SwiftUI
import ServiceManagement
import SystemConfiguration

enum SectionID: String, CaseIterable {
    case overview = "网络概览", diagnostics = "网络诊断", driver = "驱动管理", preferences = "偏好设置"
    var symbol: String {
        switch self {
        case .overview: return "chart.xyaxis.line"
        case .diagnostics: return "waveform.path.ecg"
        case .driver: return "cpu"
        case .preferences: return "gearshape"
        }
    }
}
enum DockMode: String, CaseIterable {
    case window = "仅窗口打开时", always = "始终显示", hidden = "始终隐藏"
}

enum Page { case main, settings, advanced, remove, stop }

@MainActor final class Model: ObservableObject {
    let monitor = Monitor()
    @Published var section: SectionID = .overview
    @Published var dock = DockMode(rawValue:UserDefaults.standard.string(forKey:"dockMode") ?? "") ?? .window {
        didSet { UserDefaults.standard.set(dock.rawValue,forKey:"dockMode"); updateAppearance?() }
    }
    @Published var menuVisible = UserDefaults.standard.object(forKey:"menuVisible") as? Bool ?? true {
        didSet { UserDefaults.standard.set(menuVisible,forKey:"menuVisible"); updateAppearance?() }
    }
    var openDesktop: ((SectionID)->Void)?
    var updateAppearance: (()->Void)?
    @Published var data = Snapshot()
    @Published var page = Page.main
    @Published var busy: Action?
    @Published var note = ""
    @Published var atLogin = SMAppService.mainApp.status == .enabled
    @Published var done = false
    var onUpdate: ((Snapshot)->Void)?
    var showAgain: (()->Void)?
    private var reading = false
    private var clearNote: Timer?

    func refresh() {
        guard !reading, busy == nil else { return }
        reading = true
        DispatchQueue.global(qos:.utility).async {
            let value = Snapshot.read()
            DispatchQueue.main.async {
                self.reading = false
                guard self.busy == nil else { return }
                if !self.done || self.data != value { self.data = value }
                self.done = true
                self.onUpdate?(value)
            }
        }
    }
    func notify(_ message:String) {
        clearNote?.invalidate()
        note = message
        clearNote = Timer.scheduledTimer(withTimeInterval:3.2,repeats:false) { [weak self] _ in
            DispatchQueue.main.async { self?.note = "" }
        }
    }
    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType:.string)
        notify("已复制 " + text)
    }
    func login(_ flag: Bool) {
        do {
            if flag { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            atLogin = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { notify("请在系统登录项中管理") ; SMAppService.openSystemSettingsLoginItems() }
    }
    func perform(_ action:Action, desktop:Bool = false) {
        guard busy == nil, done else { return }
        if action == .install {
            guard desktop, !data.installed else { return }
        } else if !data.trusted { return }
        if action == .stop && page != .stop { return }
        if action == .remove && page != .remove && !desktop { return }
        busy = action
        page = .main
        note = ""
        DispatchQueue.global(qos:.userInitiated).async {
            let error = action.execute()
            DispatchQueue.main.async {
                self.busy = nil
                self.refresh()
                if let error, error != "已取消" {
                    let alert = NSAlert()
                    alert.messageText = action.rawValue + "未完成"
                    alert.informativeText = error
                    NSApp.activate(ignoringOtherApps:true)
                    alert.runModal()
                } else if error == nil && action == .install {
                    let alert = NSAlert()
                    alert.messageText = "驱动已安装"
                    alert.informativeText = "请插回带网线的扩展坞，等待分配 IP 地址，然后打开网络概览。"
                    alert.addButton(withTitle:"打开网络概览")
                    alert.runModal()
                    self.section = .overview
                } else if error == nil && action == .remove {
                    let alert = NSAlert()
                    alert.messageText = "已移除 Edimax 驱动"
                    let canOpen = vendorAvailable()
                    alert.informativeText = canOpen ? "如需恢复官方驱动，保持扩展坞断开，点击 Activate 并按提示重启。" : "如需恢复官方驱动，请从 ASIX 获取官方安装包，按厂商说明激活并重启。"
                    if canOpen { alert.addButton(withTitle:"打开 ASIX") }
                    alert.addButton(withTitle:"完成")
                    if alert.runModal() == .alertFirstButtonReturn && canOpen {
                        NSWorkspace.shared.open(URL(fileURLWithPath:vendorApp))
                    }
                    return
                } else {
                    self.notify(error ?? (action == .restart ? "已重启，正在检查连接" : "操作完成"))
                }
                if !desktop { self.showAgain?() }
            }
        }
    }
}

struct MenuPanel: View {
    @ObservedObject var model: Model
    var s: Snapshot { model.data }
    var tint: Color { s.connected ? Color(nsColor:.systemGreen) : (s.running ? .orange : .secondary) }
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:10) {
                if model.page == .main {
                    Image(nsImage: PortIcon(s).image()).resizable().scaledToFit()
                        .frame(width:30,height:30).accessibilityHidden(true)
                } else {
                    Button { model.page = model.page == .stop ? .advanced : model.page == .remove ? .settings : .main } label:{
                        Image(systemName:"chevron.left").frame(width:24,height:28).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("返回")
                }
                Text(title).font(.system(size:16,weight:.semibold))
                Spacer()
                if model.page == .main {
                    Button { model.openDesktop?(.overview) } label: {
                        Image(systemName:"macwindow").font(.system(size:16)).frame(width:28,height:28).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("打开 EtherLink").help("打开 EtherLink")
                    Button {
                        model.page = NSEvent.modifierFlags.contains(.option) ? .advanced : .settings
                    } label: { Image(systemName:"gearshape").font(.system(size:16)).frame(width:28,height:28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("设置").help("设置")
                }
            }.padding(.bottom,14)
            switch model.page {
            case .main: main
            case .settings: settings
            case .advanced: advanced
            case .remove: confirm(removing:true)
            case .stop: confirm(removing:false)
            }
        }
        .disabled(model.busy != nil)
        .padding(16).frame(width:332,height:346,alignment:.topLeading)
    }
    var title: String {
        switch model.page {
        case .main: return "EtherLink"
        case .settings: return "设置"
        case .advanced: return "高级管理"
        case .remove: return "卸载与回退"
        case .stop: return "停止驱动？"
        }
    }
    @ViewBuilder var main: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:9) {
                Circle().fill(tint).frame(width:9,height:9).padding(4).background(tint.opacity(0.13),in:Circle())
                Text(!model.done ? "检查中" : s.state).font(.system(size:15,weight:.semibold))
                Spacer()
                Text(s.detail).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(height:35)
            Divider().padding(.vertical,7)
            row("IPv4 地址",s.address,icon:"number")
            row("网关",s.gateway,icon:"point.3.connected.trianglepath.dotted")
            HStack(spacing:8) {
                smallIcon("speedometer")
                Text("协商速率").foregroundStyle(.secondary)
                Spacer()
                if s.link && !s.readable && s.logExists {
                    Button("授权读取…") { model.perform(.grant) }.buttonStyle(.link)
                        .help("仅允许当前账户读取 Edimax 驱动日志")
                } else {
                    Text(s.link ? (s.rate.isEmpty ? "等待链路记录" : s.rate) : "—").fontWeight(.medium)
                }
            }.frame(height:33)
        }.padding(.horizontal,13).padding(.vertical,9)
        .background(Color.primary.opacity(0.044),in:RoundedRectangle(cornerRadius:14))
        .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(Color.primary.opacity(0.055)))
        HStack(spacing:8) {
            if let action = model.busy {
                ProgressView().controlSize(.small)
                Text("正在" + action.rawValue + "…")
            } else if !model.note.isEmpty {
                Text(model.note)
            } else {
                Image(systemName:"cpu")
                Text("Edimax  0.1.3")
                Spacer()
                Text(s.running ? "驱动运行中" : (s.loaded ? "等待启动" : "驱动未运行"))
            }
        }.font(.system(size:12)).foregroundStyle(.secondary).padding(.horizontal,3).frame(height:43)
        Spacer(minLength:0)
        HStack(spacing:9) {
            Button {
                if !s.installed { model.openDesktop?(.driver) }
                else { model.perform(s.loaded ? .restart : .start) }
            } label: {
                Label(!s.installed ? "安装驱动…" : s.loaded ? "重启驱动" : "启动驱动",systemImage:!s.installed ? "arrow.down.circle" : s.loaded ? "arrow.clockwise" : "play.fill")
                    .frame(maxWidth:.infinity)
            }.disabled((s.installed && !s.trusted) || !model.done)
            Button { NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Network-Settings.extension")!) } label:{
                Label("网络设置",systemImage:"network").frame(maxWidth:.infinity)
            }
        }.controlSize(.large)
    }
    func smallIcon(_ icon:String)->some View {
        Image(systemName:icon).frame(width:16).font(.system(size:12)).foregroundStyle(.secondary)
    }
    func row(_ name:String, _ value:String,icon:String)->some View {
        HStack(spacing:8) {
            smallIcon(icon)
            Text(name).foregroundStyle(.secondary)
            Spacer()
            if value.isEmpty { Text("—") } else {
                Button { model.copy(value) } label: {
                    Text(value).font(.system(size:13,weight:.medium,design:.monospaced))
                }.buttonStyle(.plain).help("点击复制").accessibilityLabel("复制\(name) \(value)")
            }
        }.frame(height:33)
    }
    func command(_ title:String,_ symbol:String,run:@escaping ()->Void)->some View {
        Button(action:run) {
            HStack(spacing:10) {
                smallIcon(symbol)
                Text(title)
                Spacer()
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.frame(height:33).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var settings: some View {
        VStack(alignment:.leading,spacing:3) {
            Toggle("登录时启动 EtherLink",isOn:Binding(get:{model.atLogin},set:model.login)).toggleStyle(.switch).controlSize(.small)
            Text("退出 EtherLink 不影响驱动运行。").foregroundStyle(.secondary).font(.caption)
            Divider().padding(.vertical,7)
            command(s.readable ? "撤销日志读取权限…" : "授权读取协商速率…","speedometer") {
                model.perform(s.readable ? .revoke : .grant)
            }.disabled(!s.trusted || !s.logExists)
            command("打开偏好设置","slider.horizontal.3") { model.openDesktop?(.preferences) }
            command("卸载并回退到 ASIX…","arrow.uturn.backward") { model.page = .remove }.disabled(!s.trusted)
            Spacer()
            Divider()
            HStack {
                Text(model.note.isEmpty ? "EtherLink  \(appVersion)" : model.note).foregroundStyle(.secondary).font(.caption)
                Spacer()
                Button("退出工具") { NSApp.terminate(nil) }
            }.padding(.top,7)
        }.padding(.horizontal,3)
    }
    var advanced: some View {
        VStack(alignment:.leading, spacing:15) {
            Text("AX88179 (Edimax)").font(.headline)
            Text("停止会释放 USB 网卡并断开有线网络。普通退出菜单栏工具不需要停止驱动。")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            command("临时停止驱动…","pause.circle") { model.page = .stop }.disabled(!s.loaded || !s.trusted)
            Spacer()
            Text("下次开机自动恢复，或返回主面板手动启动。").font(.caption).foregroundStyle(.secondary)
        }
    }
    func confirm(removing:Bool)->some View {
        VStack(alignment:.leading,spacing:13) {
            Label(removing ? "将移除第三方驱动" : "有线连接会立即中断",systemImage:"exclamationmark.triangle.fill")
                .font(.headline).foregroundStyle(.orange)
            Text(removing ? "请先连好 Wi-Fi，安全推出外接盘并拔下扩展坞。确认后将移除 Edimax 后台服务、虚拟网口和运行日志。恢复官方驱动为可选步骤。" : "请先确认 Wi-Fi 可用。停止后，驱动会在下次开机时自动启动。你也可以随时从主面板重新启动。")
                .fixedSize(horizontal:false,vertical:true)
            Text(removing ? "需要手动激活官方驱动并重启。原来无法获取 IP 的问题可能再次出现。" : "此操作不卸载驱动。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Spacer()
            HStack {
                Button("取消") { model.page = .main }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(removing ? "确认卸载…" : "确认停止…",role:.destructive) { model.perform(removing ? .remove : .stop) }
            }.controlSize(.large)
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    let model = Model()
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    let pop = NSPopover()
    var poll: Timer?
    var lastCheck = Date.distantPast
    private var displayedIcon: PortIcon?
    private var interfaceStore: SCDynamicStore?
    var panel: NSPanel?
    var desktop: NSWindow?
    var sampling: Timer?
    var closing = false
    private var loginLaunch: Bool {
        if CommandLine.arguments.contains("--login") { return true }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let tag = event?.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue
        return tag == keyAELaunchedAsLogInItem || tag == keyAELaunchedAsServiceItem
            || event?.paramDescriptor(forKeyword:AEKeyword(keyAELaunchedAsLogInItem)) != nil
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        item.autosaveName = "AXEthernetMenu"
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.setAccessibilityLabel("EtherLink")
        makeMenus()
        model.openDesktop = { [weak self] section in self?.openWindow(section) }
        model.updateAppearance = { [weak self] in self?.applyPresentation() }
        applyPresentation()
        let view = NSHostingController(rootView:MenuPanel(model:model))
        pop.contentViewController = view
        pop.contentSize = NSSize(width:332,height:346)
        pop.behavior = .transient
        pop.delegate = self
        pop.animates = false
        model.onUpdate = { [weak self] s in self?.render(s) }
        model.showAgain = { [weak self] in self?.present() }
        render(Snapshot())
        model.refresh()
        // Refresh the badge immediately on cable and DHCP changes, even with the menu closed.
        let keys = ["State:/Network/Interface/feth0/Link", "State:/Network/Interface/feth0/IPv4"]
        if let store = SCDynamicStoreCreate(nil, "AXEthernetMenu.Link" as CFString, { _,_,_ in
            DispatchQueue.main.async {
                (NSApp.delegate as? AppDelegate)?.model.refresh()
            }
        }, nil), SCDynamicStoreSetNotificationKeys(store, keys as CFArray, nil),
           SCDynamicStoreSetDispatchQueue(store, .main) {
            interfaceStore = store
        }
        poll = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            DispatchQueue.main.async {
                guard let me = self else { return }
                if me.pop.isShown || me.panel?.isVisible == true || me.desktop?.isVisible == true || Date().timeIntervalSince(me.lastCheck) >= 20 {
                    me.lastCheck = Date()
                    me.model.refresh()
                }
            }
        }
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.5) { self.present() }
        } else if !loginLaunch {
            openWindow(FileManager.default.fileExists(atPath:driver) ? .overview : .driver)
        }
    }
    func render(_ s: Snapshot) {
        let icon = PortIcon(s)
        if displayedIcon != icon {
            item.button?.image = icon.image()
            displayedIcon = icon
        }
        item.button?.setAccessibilityValue(s.state)
        item.button?.toolTip = ["EtherLink",s.state,s.address,s.rate].filter{!$0.isEmpty}.joined(separator:" · ")
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        openWindow(model.section)
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { false }
    func windowWillClose(_ notification:Notification) {
        guard (notification.object as? NSWindow) === desktop else {return}
        closing = true
        sampling?.invalidate()
        sampling = nil
        DispatchQueue.main.async { self.applyPresentation() }
    }
    func applyPresentation() {
        item.isVisible = model.menuVisible
        let show = model.dock == .always || (model.dock == .window && !closing && desktop?.isVisible == true)
        let policy:NSApplication.ActivationPolicy = show ? .regular : .accessory
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
    }
    func openWindow(_ section:SectionID) {
        if pop.isShown { pop.performClose(nil) }
        panel?.orderOut(nil)
        model.page = .main
        model.section = section
        model.atLogin = SMAppService.mainApp.status == .enabled
        closing = false
        if desktop == nil {
            let w = NSWindow(contentRect:NSRect(x:0,y:0,width:890,height:600),
                             styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],
                             backing:.buffered,defer:false)
            w.title = "EtherLink"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView:Dashboard(model:model,monitor:model.monitor))
            w.contentMinSize = NSSize(width:810,height:560)
            w.center()
            w.setFrameAutosaveName("EtherLinkMain")
            desktop = w
        }
        if model.dock != .hidden && NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if desktop?.isMiniaturized == true { desktop?.deminiaturize(nil) }
        desktop?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        model.refresh()
        if sampling == nil {
            model.monitor.tick(model.data)
            let timer=Timer(timeInterval:1,repeats:true) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let me=self, me.desktop?.isVisible == true else { return }
                    me.model.monitor.tick(me.model.data)
                }
            }
            sampling=timer
            RunLoop.main.add(timer,forMode:.common)
        }
    }
    @objc func settingsWindow() { openWindow(.preferences) }
    @objc func overviewWindow() { openWindow(.overview) }
    func makeMenus() {
        let main=NSMenu()
        let appMenu=NSMenu(title:"EtherLink")
        let appItem = NSMenuItem()
        main.addItem(appItem)
        appItem.submenu=appMenu
        appMenu.addItem(withTitle:"关于 EtherLink",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        appMenu.addItem(withTitle:"偏好设置…",action:#selector(settingsWindow),keyEquivalent:",").target=self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"隐藏 EtherLink",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        appMenu.addItem(withTitle:"退出 EtherLink",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let window=NSMenu(title:"窗口")
        let windowItem = NSMenuItem()
        main.addItem(windowItem)
        windowItem.submenu=window
        window.addItem(withTitle:"网络概览",action:#selector(overviewWindow),keyEquivalent:"1").target=self
        window.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        window.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.mainMenu=main
    }
    @objc func togglePanel() {
        if pop.isShown { pop.performClose(nil) }
        else if let panel, panel.isVisible { panel.orderOut(nil) }
        else { present() }
    }
    func present() {
        guard let b = item.button else { return }
        model.page = .main
        model.atLogin = SMAppService.mainApp.status == .enabled
        model.refresh()
        NSApp.activate(ignoringOtherApps:true)
        if let w = b.window, w.isVisible, w.frame.width > 0, w.screen != nil && w.frame.minX >= (w.screen?.frame.minX ?? 0) {
            if !pop.isShown { pop.show(relativeTo:b.bounds,of:b,preferredEdge:.minY) }
        } else {
            if panel == nil {
                let p = NSPanel(contentRect:NSRect(x:0,y:0,width:332,height:346),styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
                p.title = "EtherLink"
                p.contentViewController = NSHostingController(rootView:MenuPanel(model:model))
                p.isReleasedWhenClosed = false
                p.center()
                panel = p
            }
            panel?.makeKeyAndOrderFront(nil)
        }
    }
    func popoverDidClose(_ notification: Notification) { model.page = .main }
    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        model.busy == nil ? .terminateNow : .terminateCancel
    }
}

@main struct Entry {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--verify-bundle") {
            guard validPayload(base) else { exit(1) }
            print("EtherLink \(appVersion) · driver payload verified")
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
