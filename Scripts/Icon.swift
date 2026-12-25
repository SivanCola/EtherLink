import AppKit
let dir = URL(fileURLWithPath:"Ethernet.iconset")
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
for base in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = base*scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        let c = NSGraphicsContext.current!.cgContext
        c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let tile = NSBezierPath(roundedRect:NSRect(x:94,y:94,width:836,height:836),xRadius:188,yRadius:188)
        NSGradient(starting:NSColor(srgbRed:0.02,green:0.78,blue:0.7,alpha:1),ending:NSColor(srgbRed:0.02,green:0.32,blue:0.5,alpha:1))!.draw(in:tile,angle:-76)
        let socket = NSBezierPath()
        let points:[(Int,Int)] = [(282,658),(742,658),(742,389),(656,389),(656,313),(368,313),(368,389),(282,389),(282,658)]
        socket.move(to:NSPoint(x:282,y:658))
        for (x,y) in points.dropFirst(){socket.line(to:NSPoint(x:x,y:y))}
        socket.close()
        NSColor.white.setStroke()
        socket.lineWidth=54
        socket.lineJoinStyle = .round
        socket.stroke()
        NSColor.white.setFill()
        for x in [380,454,528,602] {
            NSBezierPath(roundedRect:NSRect(x:x,y:526,width:42,height:135),xRadius:13,yRadius:13).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("icon_\(base)x\(base)\(suffix).png"))
    }
}
