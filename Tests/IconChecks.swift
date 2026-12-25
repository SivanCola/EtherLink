import AppKit

@main struct IconChecks {
    static func main() {
        _ = NSApplication.shared
        var sample = Snapshot()
        assert(PortIcon(sample) == .stopped)
        sample.installed = true; sample.trusted = true; sample.loaded = true
        assert(PortIcon(sample) == .pending)
        sample.running = true
        assert(PortIcon(sample) == .unplugged)
        sample.link = true; sample.address = "169.254.1.1"
        assert(PortIcon(sample) == .pending)
        sample.address = "192.0.2.2"
        assert(PortIcon(sample) == .online)
        let canvas = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:640,pixelsHigh:270,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:canvas)
        for (row,shade) in [0.15,0.93].enumerated() {
            let y = row * 135
            NSColor(white:shade, alpha:1).setFill()
            NSBezierPath(rect:NSRect(x:0,y:y,width:640,height:135)).fill()
            for (col, state) in PortIcon.allCases.enumerated() {
                let i = state.image()
                assert(!i.isTemplate && i.size == NSSize(width:22,height:20))
                i.draw(in:NSRect(x:col*160+28,y:y+37,width:66,height:60))
                i.draw(in:NSRect(x:col*160+112,y:y+57,width:22,height:20))
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try! canvas.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"port-states.png"))
        print("All four icon states passed")
    }
}
