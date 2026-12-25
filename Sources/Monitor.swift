import Foundation
import Darwin
import Combine

struct Meter {
    let index: UInt32
    let rx, tx: UInt64
    let time: TimeInterval

    static func current() -> Meter? {
        let idx = if_nametoindex("feth0")
        guard idx > 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(idx)]
        var size = 0
        guard sysctl(&mib,6,nil,&size,nil,0)==0, size>0, size<8_000_000 else { return nil }
        var data = Data(count:size)
        return data.withUnsafeMutableBytes { (bytes:UnsafeMutableRawBufferPointer) -> Meter? in
            guard sysctl(&mib,6,bytes.baseAddress,&size,nil,0)==0 else { return nil }
            var n=0
            while n+4<=size {
                let count = Int(bytes.loadUnaligned(fromByteOffset:n,as:UInt16.self))
                guard count>=4, n+count<=size else {break}
                if bytes[n+3] == RTM_IFINFO2 && count>=MemoryLayout<if_msghdr2>.size {
                    let h = bytes.loadUnaligned(fromByteOffset:n,as:if_msghdr2.self)
                    if h.ifm_index == idx {
                        return Meter(index:idx,rx:h.ifm_data.ifi_ibytes,tx:h.ifm_data.ifi_obytes,time:ProcessInfo.processInfo.systemUptime)
                    }
                }
                n += count
            }
            return nil
        }
    }
    func delta(_ old: Meter) -> Sample? {
        let t = time-old.time
        guard index==old.index, rx>=old.rx, tx>=old.tx, t>0.1, t<4 else { return nil }
        return Sample(download:Double(rx-old.rx)/t, upload:Double(tx-old.tx)/t, time:time)
    }
}

struct Sample {
    let download, upload, time: Double
    static func display(_ bytes:Double) -> (String,String) {
        let units = ["B/s","KB/s","MB/s","GB/s"]
        var value=bytes, i=0
        while value >= 1000 && i<3 { value /= 1000; i+=1 }
        return (String(format:i==0 || value>=100 ? "%.0f":"%.1f",value), units[i])
    }
}

struct CheckResult: Equatable {
    var ok: Bool
    var value: String
    var info: String
}

struct Report: Equatable {
    var lease: CheckResult?
    var ping: CheckResult?
    var web: CheckResult?
    var date = Date()
    var network = ""

    static func pingResult(_ output: String) -> CheckResult {
        let lines=output.components(separatedBy:.newlines)
        guard let part=lines.first(where:{$0.contains("packet loss")})?.split(separator:",").last,
              let raw=part.split(separator:" ").first, let loss=Double(raw.dropLast()) else {
            return CheckResult(ok:false,value:"未完成",info:"无法读取网关测试结果")
        }
        let times=lines.first(where:{$0.contains("min/avg/max")})?.components(separatedBy:" = ").last?.split(separator:"/") ?? []
        let latency = times.count>1 ? Double(times[1]) : nil
        let count = lines.first(where: { $0.contains("packet loss") })?.split(separator:",").dropFirst().first?.split(separator:" ").first
        let received = count.map { String($0) + "/5 应答 · " } ?? ""
        return CheckResult(ok:loss==0 && latency != nil,value:latency.map{ String(format:"%.2f ms",$0) } ?? "无应答",
                           info:received + String(format:"丢包 %.0f%%",loss))
    }

    static func check(_ s:Snapshot, progress:(Report)->Void) {
        var r = Report(network:s.address + "/" + s.gateway)
        let (rc, summary) = run("/usr/sbin/ipconfig",["getsummary","feth0"])
        let states = summary.components(separatedBy:.newlines).map{$0.trimmingCharacters(in:.whitespaces)}
        let lease = rc == 0 && s.connected && states.contains(where:{["State : BOUND","State : RENEW","State : REBIND"].contains($0)})
        r.lease = CheckResult(ok:lease,value:lease ? "租约有效" : "无有效租约",info:s.address.isEmpty ? "尚未取得 IPv4 地址" : s.address)
        progress(r)
        var addr=in_addr()
        if s.connected && inet_pton(AF_INET,s.gateway,&addr)==1 && inet_pton(AF_INET,s.address,&addr)==1 {
            let (_,out) = run("/sbin/ping",["-n","-q","-b","feth0","-S",s.address,"-c","5","-t","7",s.gateway])
            r.ping=pingResult(out)
        } else { r.ping = CheckResult(ok:false,value:"已跳过",info:"有线接口没有可用网关") }
        progress(r)
        // Use the system route for HTTPS so this works with tunnel-provided DNS addresses.
        let args=["-q","-4","--noproxy","*","--connect-timeout","4","--max-time","7","-s","-o","/dev/null","-w","%{http_code}|%{local_ip}|%{time_total}","https://www.apple.com.cn/"]
        let (exit,result) = run("/usr/bin/curl",args)
        let parts=result.components(separatedBy:"|")
        if exit==0, parts.count==3, let status=Int(parts[0]), let sec=Double(parts[2]) {
            let path = s.connected && parts[1] == s.address ? "有线直连" : "系统路径"
            r.web = CheckResult(ok:(200..<400).contains(status),value:"HTTP \(status)",info:"\(path) · \(Int(sec*1000)) ms")
        } else { r.web=CheckResult(ok:false,value:"连接失败",info:exit == 28 ? "请求超时" : "网络错误 \(exit)") }
        r.date = Date()
        progress(r)
    }
}

@MainActor final class Monitor: ObservableObject {
    @Published var points: [Sample] = []
    @Published var uptime: TimeInterval?
    @Published var report: Report?
    @Published var testing = false
    private var last: Meter?
    private var pid: Int32 = 0
    private var began: TimeInterval?
    func tick(_ s:Snapshot) {
        let next=Meter.current()
        if let next, let last, let p=next.delta(last) {
            points=Array((points.filter{p.time - $0.time <= 60} + [p]).suffix(61))
        } else if !points.isEmpty { points=[] }
        last=next
        if s.pid != pid {
            pid=s.pid
            began=nil
            var process=kinfo_proc()
            var size=MemoryLayout<kinfo_proc>.size
            var mib=[CTL_KERN,KERN_PROC,KERN_PROC_PID,pid]
            if pid>0 && sysctl(&mib,4,&process,&size,nil,0)==0 && size>0 {
                let seconds=Double(process.kp_proc.p_un.__p_starttime.tv_sec)
                if seconds>0 { began=seconds }
            }
        }
        uptime = began.map{ max(0,Date().timeIntervalSince1970-$0) }
    }
    func diagnose(_ s:Snapshot) {
        guard !testing else { return }
        testing=true
        report=Report(network:s.address + "/" + s.gateway)
        DispatchQueue.global(qos:.utility).async {
            Report.check(s) { next in
                DispatchQueue.main.async {
                    self.report=next
                    if next.web != nil { self.testing=false }
                }
            }
        }
    }
}
