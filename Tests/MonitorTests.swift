import Foundation
@main struct MonitorTests {
    @MainActor static func main() {
        let a=Meter(index:21,rx:UInt64(UInt32.max)-200,tx:200,time:1)
        let b=Meter(index:21,rx:UInt64(UInt32.max)+100,tx:800,time:2.5)
        assert(b.delta(a)?.download == 200 && b.delta(a)?.upload == 400)
        assert(Meter(index:22,rx:b.rx,tx:b.tx,time:3).delta(a)==nil)
        assert(Meter(index:21,rx:0,tx:0,time:3).delta(b)==nil)
        assert(Meter(index:21,rx:b.rx,tx:b.tx,time:10).delta(b)==nil)
        assert(Report.pingResult("5 packets transmitted, 5 packets received, 0.0% packet loss\nround-trip min/avg/max/stddev = 0.5/1.11/2.0/0.3 ms").value == "1.11 ms")
        assert(!Report.pingResult("5 packets transmitted, 0 packets received, 100.0% packet loss").ok)
        assert(!Report.pingResult("bad").ok)
        assert(Sample.display(2_500_000).1=="MB/s")
        print("Meter, restart, counter rollover, rate, latency and loss checks passed")
    }
}
