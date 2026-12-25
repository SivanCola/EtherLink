import AppKit

enum PortIcon: CaseIterable {
    case online, pending, unplugged, stopped

    init(_ state: Snapshot) {
        if !state.installed || !state.loaded { self = .stopped }
        else if !state.trusted || !state.running { self = .pending }
        else if !state.link { self = .unplugged }
        else { self = state.validIP ? .online : .pending }
    }

    func image() -> NSImage {
        let icon = NSImage(size:NSSize(width:22,height:20),flipped:false) { _ in
            func color(_ rgb: Int) -> NSColor {
                NSColor(srgbRed:CGFloat(rgb >> 16)/255, green:CGFloat((rgb >> 8) & 255)/255,
                        blue:CGFloat(rgb & 255)/255, alpha:1)
            }
            func stroke(_ points: [(CGFloat, CGFloat)], _ width: CGFloat, _ ink: NSColor) {
                let line = NSBezierPath()
                line.move(to: NSPoint(x:points[0].0, y:points[0].1))
                for (x,y) in points.dropFirst() { line.line(to:NSPoint(x:x,y:y)) }
                line.lineWidth = width
                line.lineCapStyle = .round
                line.lineJoinStyle = .round
                ink.setStroke()
                line.stroke()
            }
            let muted = self == .stopped
            let navy = color(0x102A40)
            let shell = NSBezierPath(roundedRect:NSRect(x:0.5,y:2.5,width:19,height:16),xRadius:4,yRadius:4)
            NSGradient(starting:color(muted ? 0x8897A6 : 0x1299C4),
                       ending:color(muted ? 0xE1E7ED : 0x77FFE5))!.draw(in:shell,angle:90)
            shell.lineWidth = 1
            navy.setStroke()
            shell.stroke()

            // The stepped notch and four contacts stay legible at menu-bar size.
            let socket = NSBezierPath()
            socket.move(to:NSPoint(x:3.5,y:15.5))
            for (x,y) in [(16.5,15.5),(16.5,8.5),(13.0,8.5),(13.0,5.5),
                          (7.0,5.5),(7.0,8.5),(3.5,8.5)] {
                socket.line(to:NSPoint(x:x,y:y))
            }
            socket.close()
            socket.lineJoinStyle = .round
            socket.lineWidth = 1
            navy.set()
            socket.fill()
            socket.stroke()
            for x:CGFloat in [5.5,8.5,11.5,14.5] {
                stroke([(x,15),(x,12.5)],1.45,color(muted ? 0xD2DEE4 : 0xFFDE82))
            }
            let lamp = NSBezierPath(ovalIn:NSRect(x:13,y:0.75,width:8,height:8))
            let fill: Int
            switch self {
            case .online:    fill = 0x54F88C
            case .pending:   fill = 0xFFCC54
            case .unplugged: fill = 0xFF7566
            case .stopped:   fill = 0xD2DAE4
            }
            color(fill).setFill()
            lamp.fill()
            lamp.lineWidth = 1.2
            navy.setStroke()
            lamp.stroke()
            switch self {
            case .online:
                stroke([(15.25,4.75),(16.6,3.5),(18.9,6)],1.25,navy)
            case .pending:
                stroke([(17,6.75),(17,4.75),(18.5,4)],1.2,navy)
            case .unplugged:
                stroke([(15.75,6),(18.25,3.5)],1.3,navy)
                stroke([(15.75,3.5),(18.25,6)],1.3,navy)
            case .stopped:
                stroke([(15.4,4.75),(18.6,4.75)],1.35,navy)
            }
            return true
        }
        icon.isTemplate = false
        return icon
    }
}
