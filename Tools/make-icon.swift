import AppKit
import Foundation
let destination=CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath:destination,withIntermediateDirectories:true)
for size in [16,32,64,128,256,512,1024] {
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:size*4,bitsPerPixel:32)!
    rep.size=NSSize(width:size,height:size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
    let s=CGFloat(size)
    let tile = NSRect(x:s*0.07,y:s*0.07,width:s*0.86,height:s*0.86)
    NSColor.white.setFill()
    NSBezierPath(roundedRect:tile,xRadius:s*0.19,yRadius:s*0.19).fill()
    let text = "post" as NSString
    let font = NSFont.systemFont(ofSize:s*0.285,weight:.black)
    let attributes: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:NSColor.black,
                                                   .kern: -s*0.003]
    let measured = text.size(withAttributes:attributes)
    let dotSize=s*0.079
    let gap=s*0.012
    let start=(s-measured.width-gap-dotSize)/2
    let originY=(s-measured.height)/2+s*0.006
    text.draw(at:NSPoint(x:start,y:originY),withAttributes:attributes)
    let dot=NSBezierPath(ovalIn:NSRect(x:start+measured.width+gap,
                                     y:originY+font.descender.magnitude+s*0.008,
                                     width:dotSize,height:dotSize))
    NSGradient(colors:[NSColor(calibratedRed:1,green:0.74,blue:0,alpha:1),
                       NSColor(calibratedRed:1,green:0.16,blue:0.30,alpha:1),
                       NSColor(calibratedRed:0.84,green:0,blue:0.75,alpha:1)])!
        .draw(in:dot,angle:90)
    NSGraphicsContext.restoreGraphicsState()
    let data=rep.representation(using:.png,properties:[:])!
    let names: [Int:[String]]=[16:["icon_16x16"],32:["icon_16x16@2x","icon_32x32"],64:["icon_32x32@2x"],128:["icon_128x128"],256:["icon_128x128@2x","icon_256x256"],512:["icon_256x256@2x","icon_512x512"],1024:["icon_512x512@2x"]]
    for name in names[size]! {try data.write(to:URL(fileURLWithPath:destination).appendingPathComponent(name+".png"))}
}
