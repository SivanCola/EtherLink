import Foundation

@main struct ActionTests {
    static func main() {
        // Isolated command tests: no administrator rights or system service operations.
        precondition(geteuid() != 0)
        let mocks = """
        loaded=1
        launchctl() {
            case "$1" in
              print) [ "$loaded" = 1 ] && echo 'pid = 123' || return 1;;
              bootout) [ "$2" = system/com.edimax.ax88179.driver ]; echo bootout; loaded=0;;
              bootstrap) [ "$2" = system ] && [ "$3" = '\(plist)' ]; echo bootstrap; loaded=1;;
              *) exit 99;;
            esac
        }
        verify() { :; }
        pgrep() { return 1; }
        ifconfig() { [ "$1" = feth0 ]; }
        cleanup() { [ "$1" = --cleanup-interfaces ] && echo cleanup; }
        sleep() { exit 97; }
        mockLogged() { echo "log $1"; }
        mockRemove() { echo "remove $2"; }
        ioreg() { echo "$hardware"; }
        codesign() { :; }
        mktemp() { echo fake; }
        cp() { :; }
        unlink() { :; }
        stat() {
            case "$2" in %u) echo 0;; %Lp) echo 755;; *) echo '0:1';; esac
        }
        id() { echo '\(getuid())'; }
        """
        func simulated(_ action:Action, attached:Bool=false, wrongHash:Bool=false)->(Int32,String) {
            var body = action.command
            let boundary = body.range(of:action == .install ? "dir=/Library/PrivilegedHelperTools" : "verify \(driver)")!
            body = String(body[boundary.lowerBound...])
            body = body.replacingOccurrences(of:driver + " --cleanup-interfaces",with:"cleanup --cleanup-interfaces")
              .replacingOccurrences(of:"file=\(logPath)",with:"file=/bin/sh")
              .replacingOccurrences(of:"/bin/bash \"$script\" remove",with:"mockRemove \"$script\" remove")
              .replacingOccurrences(of:"/bin/bash \"$script\" install",with:"mockRemove \"$script\" install")
              .replacingOccurrences(of:"dir=/Library/PrivilegedHelperTools",with:"dir=/Library")
              .replacingOccurrences(of:"chmod ",with:"mockLogged ")
            let script = "set -eu\n" + mocks + "\nloaded=\(action == .start ? 0 : 1)\nhardware='\(attached ? "AX88179@001 matched, active" : "")'\n" + (wrongHash ? "verify() { exit 42; }\n" : "") + body
            return run("/bin/sh",["-c",script])
        }
        for (action,expected) in [(Action.start,"bootstrap"),(.stop,"bootout\ncleanup"),(.restart,"bootout\ncleanup\nbootstrap"),(.remove,"remove remove"),(.grant,"log +a"),(.revoke,"log -a")] {
            let (rc, out) = simulated(action)
            print(action.rawValue,rc,out)
            guard rc==0 && out==expected && simulated(action,wrongHash:true).0==42 else {exit(1)}
        }
        let denied = simulated(.remove,attached:true)
        assert(denied.0 != 0 && denied.1.contains("拔下扩展坞"))
        let install = simulated(.install)
        assert(install.0 == 0 && install.1 == "remove install")
        assert(simulated(.install,wrongHash:true).0 == 42)
        assert(simulated(.install,attached:true).0 != 0)
        print("All simulated actions, mismatched build rejection and attached device guard passed")
    }
}
