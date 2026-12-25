import Foundation
@main struct Checks {
    static func main() {
        assert(logRate("mock [LINK] 1000 Mbps full-duplex") == "1 Gbps · 全双工")
        assert(logRate("[LINK] 1000 Mbps full-duplex\n[LINK] No carrier; disconnected") == nil)
        assert(logRate("[LINK] 1000 Mbps full-duplex\n[*] Experimental AX88179") == nil)
        assert(logRate("[LINK] 100 Mbps half-duplex (reconnected)") == "100 Mbps · 半双工")
        var s=Snapshot()
        assert(!s.installed && !s.connected)
        assert(shellQuote("a'b") == "'a'\\''b'")
        let payload = "out/EtherLink.app/Contents/Resources/Driver/"
        assert(validPayload(payload))
        assert(!validPayload("out/missing"))
        assert(canInstall(from:URL(fileURLWithPath:"/Applications/EtherLink.app")))
        assert(!canInstall(from:URL(fileURLWithPath:"/Volumes/EtherLink/EtherLink.app")))
        assert(digest(payload + "edimax_driver") == binaryDigest)
        assert(digest(payload + "remove-service") == helperDigest)
        assert(digest(payload + "service.sh") == scriptDigest)
        assert(digest(payload + "com.edimax.ax88179.driver.plist") == plistDigest)
        s.address="169.254.1.2"; assert(!s.validIP)
        for action in Action.allCases {
            assert(run("/bin/sh",["-n","-c",action.command]).0==0)
            if action == .install {
                assert(action.command.contains(scriptDigest))
            } else {
                assert(action.command.contains(binaryDigest) && action.command.contains(plistDigest))
            }
        }
        print("Snapshot, rate parser, service hashes and command syntax OK")
    }
}
