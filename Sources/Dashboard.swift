import SwiftUI
import AppKit

private let sea = Color(nsColor:NSColor(name:nil) { appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        ? NSColor(srgbRed:0.22,green:0.86,blue:0.78,alpha:1)
        : NSColor(srgbRed:0,green:0.49,blue:0.47,alpha:1)
})
private let violet = Color.indigo

private struct Glass: NSViewRepresentable {
    func makeNSView(context:Context)->NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }
    func updateNSView(_ nsView:NSVisualEffectView,context:Context) {}
}
private struct Card<Content:View>: View {
    @ViewBuilder let content: ()->Content
    var body: some View {
        content().padding(19).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color(nsColor:.controlBackgroundColor).opacity(0.89),in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.primary.opacity(0.09)))
            .shadow(color:.black.opacity(0.025),radius:3,y:2)
    }
}

private struct HistoryGraph:View {
    let samples:[Sample]
    @State var focus:CGFloat?
    private var peak:Double {
        let v=max(1000,samples.map{max($0.download,$0.upload)}.max() ?? 0)
        let unit=pow(10.0,floor(log10(v)))
        return ceil(v/unit*2)*unit/2
    }
    var body:some View {
        let top=peak
        let last=samples.last?.time ?? 0
        VStack(spacing:7) {
            GeometryReader { geo in
                let width=geo.size.width
                let height=max(1,geo.size.height-8)
                let nearest=focus.flatMap { x in
                    samples.min { abs(last-$0.time-60*(1-x/width)) < abs(last-$1.time-60*(1-x/width)) }
                }
                Canvas { ctx,size in
                    for index in 0...3 {
                        let y = 4 + height*CGFloat(index)/3
                        var line=Path()
                        line.move(to:CGPoint(x:0,y:y))
                        line.addLine(to:CGPoint(x:size.width,y:y))
                        ctx.stroke(line,with:.color(.secondary.opacity(0.19)),style:StrokeStyle(lineWidth:0.8,dash:index==3 ? []:[3,4]))
                    }
                    for (key,color) in [(\Sample.download,sea),(\Sample.upload,violet)] {
                        let points=samples.map { p in
                            CGPoint(x:width*max(0,1-(last-p.time)/60),y:4+height*(1-p[keyPath:key]/top))
                        }
                        guard let start=points.first, let end=points.last else { continue }
                        var path=Path()
                        path.move(to:start)
                        var prev=start
                        for p in points.dropFirst() {
                            let mid=(prev.x+p.x)/2
                            path.addCurve(to:p,control1:CGPoint(x:mid,y:prev.y),control2:CGPoint(x:mid,y:p.y))
                            prev=p
                        }
                        var area=path
                        area.addLine(to:CGPoint(x:end.x,y:height+4))
                        area.addLine(to:CGPoint(x:start.x,y:height+4))
                        area.closeSubpath()
                        ctx.fill(area,with:.linearGradient(Gradient(colors:[color.opacity(0.22),color.opacity(0.02)]),startPoint:.zero,endPoint:CGPoint(x:0,y:height)))
                        ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:2,lineCap:.round,lineJoin:.round))
                        ctx.fill(Path(ellipseIn:CGRect(x:end.x-3,y:end.y-3,width:6,height:6)),with:.color(color))
                    }
                }
                if let p=nearest, let x=focus, abs((last-p.time)-60*(1-x/width)) < 1.5 {
                    let d=Sample.display(p.download), u=Sample.display(p.upload)
                    Rectangle().fill(.secondary.opacity(0.35)).frame(width:1).offset(x:x)
                    VStack(alignment:.leading,spacing:4) {
                        Text("↓ \(d.0) \(d.1)").foregroundStyle(sea)
                        Text("↑ \(u.0) \(u.1)").foregroundStyle(violet)
                    }.font(.system(size:11,weight:.semibold,design:.monospaced)).padding(8)
                        .background(.regularMaterial,in:RoundedRectangle(cornerRadius:8))
                        .offset(x:max(0,min(x+8,width-118)),y:9)
                }
            }.contentShape(Rectangle()).onContinuousHover { phase in
                switch phase { case .active(let point): focus=point.x; case .ended: focus=nil }
            }
            HStack { Text("60 秒前"); Spacer(); Text("45"); Spacer(); Text("30"); Spacer(); Text("15"); Spacer(); Text("现在") }
                .font(.system(size:10,design:.rounded)).foregroundStyle(.secondary)
        }
    }
}

struct Dashboard:View {
    @ObservedObject var model:Model
    @ObservedObject var monitor:Monitor
    @State private var confirmRemoval=false
    @State private var confirmRestart=false
    @State private var confirmInstall=false
    @Environment(\.colorScheme) private var appearance
    private var s:Snapshot {model.data}
    private var accent:Color {s.connected ? .green : (s.running ? .orange : .secondary)}
    private var uptime:String {
        guard let seconds=monitor.uptime, s.running else {return "—"}
        let t=Int(seconds)
        return (t>=86400 ? "\(t/86400) 天 " : "") + String(format:"%02d:%02d:%02d",(t/3600)%24,(t/60)%60,t%60)
    }
    private var speed:String {
        if !s.link {return "—"}
        if !s.readable {return "未授权"}
        return s.rate.isEmpty ? "协商中" : s.rate
    }
    var body:some View {
        HStack(spacing:0) {
            sidebar
            Divider()
            VStack(alignment:.leading,spacing:17) {
                HStack {
                    Text(model.section.rawValue).font(.system(size:24,weight:.bold))
                    Spacer()
                    if model.busy != nil {ProgressView().controlSize(.small)}
                    if !model.note.isEmpty {
                        Text(model.note).font(.callout).foregroundStyle(sea).lineLimit(1)
                    }
                    HStack(spacing:7) {
                        Circle().fill(accent).frame(width:8,height:8)
                        Text(model.done ? s.state : "检查中").font(.system(size:12,weight:.medium))
                    }.padding(.horizontal,11).padding(.vertical,6)
                        .background(accent.opacity(0.12),in:Capsule())
                }
                switch model.section {
                case .overview: overview
                case .diagnostics: diagnostics
                case .driver: driverPage
                case .preferences: preferences
                }
            }
            .padding(.horizontal,26).padding(.top,34).padding(.bottom,24)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .background(appearance == .dark ? Color(white:0.115) : Color(red:0.965,green:0.971,blue:0.980))
        }
        .ignoresSafeArea(.container,edges:.top)
        .frame(minWidth:810,minHeight:560)
        .tint(sea)
        .alert("重启 Edimax 驱动？",isPresented:$confirmRestart) {
            Button("取消",role:.cancel) {}
            Button("重新启动") { model.perform(.restart,desktop:true) }
        } message: {Text("有线网络会短暂断开。请确认重要传输已结束。")}
        .alert("安装 AX88179 驱动？",isPresented:$confirmInstall) {
            Button("取消",role:.cancel) {}
            Button("安装驱动…") {model.perform(.install,desktop:true)}
        } message: {Text("仅适用于 USB ID 为 0b95:1790 的设备。驱动以管理员权限开机运行，通过虚拟接口收发网络数据。请先拔下网卡，并停用 ASIX 官方驱动。")}
        .alert("卸载 Edimax 驱动？",isPresented:$confirmRemoval) {
            Button("取消",role:.cancel) {}
            Button("卸载并回退…",role:.destructive) {model.perform(.remove,desktop:true)}
        } message: {Text("请连接 Wi-Fi，安全推出外接盘并拔下扩展坞。确认后将移除 Edimax 后台服务、虚拟网口和日志。如需恢复 ASIX，请手动激活并重启。")}
    }
    var sidebar:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:9) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:41,height:41)
                Text("EtherLink").font(.system(size:20,weight:.bold,design:.rounded))
            }.padding(.leading,3).padding(.bottom,22).padding(.top,42)
            ForEach(SectionID.allCases,id:\.self) { item in
                let selected = model.section == item
                Button { model.section=item } label:{
                    HStack(spacing:11) {
                        Image(systemName:item.symbol).font(.system(size:15,weight:.medium)).frame(width:20)
                            .foregroundStyle(selected ? sea : Color.secondary)
                        Text(item.rawValue).font(.system(size:14,weight:selected ? .semibold:.regular))
                        Spacer()
                    }.padding(.horizontal,12).frame(height:38)
                        .background(selected ? sea.opacity(0.14) : .clear,in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? [.isSelected] : [])
            }
            Spacer()
            Divider().padding(.bottom,10)
            HStack(spacing:10) {
                Image(nsImage:PortIcon(s).image()).resizable().scaledToFit().frame(width:28,height:28)
                VStack(alignment:.leading,spacing:3) {
                    Text("AX88179").font(.system(size:13,weight:.semibold,design:.rounded))
                    Text(s.running ? "Edimax · feth0" : s.state).font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.horizontal,10).padding(.bottom,20)
        }.padding(.horizontal,13).frame(width:185).background(Glass())
    }
    func heading(_ text:String,_ icon:String)->some View {
        Label {Text(text).font(.system(size:15,weight:.semibold))}
            icon:{Image(systemName:icon).font(.system(size:14,weight:.medium)).foregroundStyle(sea)}
    }
    func meter(_ key:String,_ value:Double?,_ icon:String,_ color:Color)->some View {
        let speed=value.map(Sample.display) ?? ("—","")
        return HStack(alignment:.center,spacing:9) {
            Image(systemName:icon).font(.system(size:15,weight:.bold)).foregroundStyle(color)
                .frame(width:32,height:32).background(color.opacity(0.11),in:Circle())
            VStack(alignment:.leading,spacing:2) {
                Text(key).font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
                HStack(alignment:.firstTextBaseline,spacing:5) {
                    Text(speed.0).font(.system(size:25,weight:.semibold,design:.rounded)).monospacedDigit()
                    Text(speed.1).font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    func field(_ name:String,_ value:String,copy:Bool=true)->some View {
        HStack {
            Text(name).foregroundStyle(.secondary)
            Spacer(minLength:8)
            if copy && value != "" && value != "—" {
                Button { model.copy(value) } label:{
                    Text(value).font(.system(size:13,weight:.medium,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.8)
                }.buttonStyle(.plain).help("点击复制")
            } else { Text(value.isEmpty ? "—":value).fontWeight(.medium).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8) }
        }.frame(minHeight:21)
    }
    @ViewBuilder var overview:some View {
        Card {
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    heading("实时流量","waveform.path.ecg")
                    Spacer()
                    let top = Sample.display(monitor.points.map{ max($0.download,$0.upload) }.max() ?? 0)
                    Text("60 秒峰值  \(top.0) \(top.1)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                }
                HStack {
                    meter("下载",monitor.points.last?.download,"arrow.down",sea)
                    meter("上传",monitor.points.last?.upload,"arrow.up",violet)
                }
                HistoryGraph(samples:monitor.points).frame(minHeight:100)
            }
        }
        HStack(alignment:.top,spacing:15) {
            Card {
                VStack(spacing:9) {
                    HStack {heading("连接信息","network"); Spacer()}.padding(.bottom,3)
                    field("IPv4", s.address)
                    field("网关", s.gateway)
                    field("MAC", s.mac)
                    field("协商速率", speed,copy:false)
                }
            }
            Card {
                VStack(spacing:9) {
                    HStack { heading("驱动状态","cpu");Spacer() }.padding(.bottom,3)
                    field("版本",s.trusted ? "Edimax 0.1.3" : s.state,copy:false)
                    field("运行时长",uptime,copy:false)
                    Divider().frame(height:10)
                    Button {
                        model.section = .diagnostics
                        monitor.diagnose(s)
                    } label:{Label("运行网络诊断",systemImage:"stethoscope").frame(maxWidth:.infinity)}
                        .controlSize(.large).buttonStyle(.borderedProminent)
                        .disabled(monitor.testing || model.busy != nil)
                }
            }
        }
    }
    func result(_ icon:String,_ name:String,_ context:String,_ r:CheckResult?,_ active:Bool)->some View {
        HStack(spacing:14) {
            Image(systemName:icon).frame(width:34,height:34).foregroundStyle(sea)
                .background(sea.opacity(0.1),in:RoundedRectangle(cornerRadius:10)).font(.title3)
            VStack(alignment:.leading,spacing:5) {
                Text(name).font(.system(size:14,weight:.medium))
                Text(context).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if let r {
                VStack(alignment:.trailing,spacing:4) {
                    Text(r.value).fontWeight(.semibold).monospacedDigit()
                    Text(r.info).font(.callout).foregroundStyle(.secondary)
                }
                Image(systemName:r.ok ? "checkmark.circle.fill":"exclamationmark.triangle.fill").foregroundStyle(r.ok ? .green:.orange)
            } else if active { ProgressView().controlSize(.small) }
            else {Text("待检测").foregroundStyle(.secondary)}
        }.frame(minHeight:72)
    }
    var diagnostics:some View {
        let report=monitor.report
        let changed=report != nil && report?.network != s.address + "/" + s.gateway
        return VStack(alignment:.leading,spacing:17) {
            Card {
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        heading("连接检查","stethoscope")
                        Spacer()
                        Button(monitor.testing ? "检测中…" : report == nil ? "开始诊断":"重新诊断") {
                            monitor.diagnose(s)
                        }.controlSize(.large).buttonStyle(.borderedProminent).disabled(monitor.testing || model.busy != nil)
                    }
                    result("number","DHCP 地址分配","有线接口 feth0",report?.lease,monitor.testing)
                    Divider()
                    result("point.3.connected.trianglepath.dotted","网关延迟与丢包","通过 feth0 发送 5 次 Ping",report?.ping,monitor.testing && report?.lease != nil)
                    Divider()
                    result("globe","网页连通性","www.apple.com.cn",report?.web,monitor.testing && report?.ping != nil)
                    if let report, !monitor.testing {
                        Divider()
                        HStack {
                            Text(changed ? "连接已变化，请重新诊断" : "检测完成").foregroundStyle(changed ? Color.orange : Color.secondary)
                            Spacer()
                            Text(report.date,style:.time).foregroundStyle(.secondary)
                        }.font(.callout).padding(.top,4)
                    }
                }
            }
            Label("网关测试只走有线接口。网页测试使用系统路由，可能经过 Surge 隧道或 Wi-Fi。",systemImage:"info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Spacer()
        }
    }
    var driverPage:some View {
        VStack(alignment:.leading,spacing:17) {
            if !s.installed && model.done {
                Card {
                    VStack(alignment:.leading,spacing:14) {
                        heading("安装内置驱动 · AX88179","cable.connector")
                        Text("1. 在系统信息中核对 USB ID 为 0b95:1790，并准备好 Wi-Fi。")
                        Text("2. 安全推出外接磁盘，拔下扩展坞。若已启用官方 ASIX 驱动，请先停用并按提示重启。")
                        Text("3. 点击安装并完成管理员授权，成功后再插回扩展坞。")
                        HStack {
                            Text("Edimax 0.1.3 · 实验性驱动").foregroundStyle(.secondary)
                            Spacer()
                            Button("安装驱动…") { confirmInstall = true }
                                .controlSize(.large).buttonStyle(.borderedProminent)
                                .disabled(model.busy != nil || monitor.testing)
                        }
                    }.fixedSize(horizontal:false,vertical:true)
                }
            } else {
            Card {
                VStack(spacing:11) {
                    HStack {
                        heading("AX88179 · Edimax","cpu")
                        Spacer()
                        Button(s.loaded ? "重启驱动…" : "启动驱动") {
                            if s.loaded { confirmRestart=true } else { model.perform(.start,desktop:true) }
                        }.controlSize(.large).disabled(!s.trusted || model.busy != nil || monitor.testing)
                    }
                    Divider()
                    field("驱动版本",s.trusted ? "Edimax 0.1.3" : "未验证",copy:false)
                    field("安装文件校验",s.trusted ? "已匹配" : "未通过",copy:false)
                    field("进程编号",s.running ? String(s.pid) : "—")
                    field("运行时长",uptime,copy:false)
                    field("服务状态",s.running ? "运行中" : s.state,copy:false)
                }
            }
            }
            Card {
                VStack(alignment:.leading,spacing:13) {
                    heading("维护与恢复","wrench.and.screwdriver")
                    Text(s.installed && !s.trusted ? "已安装的驱动与当前应用不匹配。请使用原版本卸载旧驱动后再安装。" : "卸载将移除 Edimax 及其虚拟接口。恢复官方驱动需要重新激活并重启。")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button("查看驱动说明") {NSWorkspace.shared.open(URL(fileURLWithPath:base+"/Driver.md"))}
                        Spacer()
                        Button("卸载并回退到 ASIX…") {confirmRemoval=true}.disabled(!s.trusted || model.busy != nil || monitor.testing)
                    }
                }
            }
            Spacer()
        }
    }
    var preferences:some View {
        VStack(alignment:.leading,spacing:17) {
            Card {
                VStack(alignment:.leading,spacing:14) {
                    heading("启动与显示","macwindow")
                    preference("登录时启动 EtherLink","后台运行，不主动打开管理窗口。",Binding(get:{model.atLogin},set:model.login))
                    Divider()
                    preference("显示菜单栏图标","隐藏后仍可从应用程序打开主窗口。",$model.menuVisible)
                    Divider()
                    HStack {
                        Text("Dock 图标")
                        Spacer()
                        Picker("Dock 图标",selection:$model.dock) {
                            ForEach(DockMode.allCases,id:\.self) {Text($0.rawValue).tag($0)}
                        }.labelsHidden().fixedSize()
                    }
                }
            }
            Card {
                VStack(alignment:.leading,spacing:12) {
                    heading("协商速率","speedometer")
                    Text("从本机 Edimax 日志读取物理链路速率。权限仅限当前账户和该日志文件。")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Button(s.readable ? "撤销日志读取权限…" : "授权读取日志…") {
                        model.perform(s.readable ? .revoke:.grant,desktop:true)
                    }.disabled(!s.trusted || !s.logExists || model.busy != nil)
                }
            }
            Spacer(minLength:0)
            HStack {
                Text("EtherLink \(appVersion)   ·   退出应用不影响有线驱动").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("退出 EtherLink") { NSApp.terminate(nil) }
            }
        }
    }
    func preference(_ title:String,_ subtitle:String,_ flag:Binding<Bool>)->some View {
        HStack {
            VStack(alignment:.leading,spacing:4) {
                Text(title)
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(title,isOn:flag).labelsHidden().toggleStyle(.switch)
        }
    }
}
