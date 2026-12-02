import AppKit
import Foundation
// Reuse the approved artwork; never substitute or typeset its lettering.
let original = NSImage(contentsOfFile:CommandLine.arguments[1])!
let output = URL(fileURLWithPath:CommandLine.arguments[2])
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
let crop = NSRect(x:196,y:414,width:858,height:405)
let rendered = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:858,pixelsHigh:405,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:858*4,bitsPerPixel:32)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rendered)
original.draw(in:NSRect(x:0,y:0,width:858,height:405),from:crop,operation:.copy,fraction:1)
NSGraphicsContext.restoreGraphicsState()
let mask = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:858,pixelsHigh:405,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:858*4,bitsPerPixel:32)!
var minX=858,minY=405,maxX=0,maxY=0
for y in 0..<405 { for x in 0..<858 {
 let c=rendered.colorAt(x:x,y:y)!.usingColorSpace(.deviceRGB)!
 let l=(c.redComponent+c.greenComponent+c.blueComponent)/3
 let a=min(1,max(0,(0.60-l)/0.50))
 let pixel=mask.bitmapData!.advanced(by:y*mask.bytesPerRow+x*4)
 pixel[0]=0;pixel[1]=0;pixel[2]=0;pixel[3]=UInt8((a*255).rounded())
 if a > 0.01 {minX=min(minX,x);maxX=max(maxX,x);minY=min(minY,y);maxY=max(maxY,y)}
}}
precondition(minX>0 && minY>0 && maxX<857 && maxY<404,"Artwork touches crop boundary")
let logo=NSImage(size:NSSize(width:858,height:405));logo.addRepresentation(mask)
let logoPath=URL(fileURLWithPath:"macos/Resources/PostWordmark.png")
try mask.representation(using:.png,properties:[:])!.write(to:logoPath)
let names=[16:["icon_16x16"],32:["icon_16x16@2x","icon_32x32"],64:["icon_32x32@2x"],128:["icon_128x128"],256:["icon_128x128@2x","icon_256x256"],512:["icon_256x256@2x","icon_512x512"],1024:["icon_512x512@2x"]]
for size in [16,32,64,128,256,512,1024] {
 let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:size*4,bitsPerPixel:32)!
 NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
 NSGraphicsContext.current!.imageInterpolation = .high
 let s=CGFloat(size)
 NSColor.white.setFill()
 NSBezierPath(roundedRect:NSRect(x:s*0.07,y:s*0.07,width:s*0.86,height:s*0.86),xRadius:s*0.19,yRadius:s*0.19).fill()
 let w=s*0.73,h=w*405/858
 logo.draw(in:NSRect(x:(s-w)/2,y:(s-h)/2,width:w,height:h))
 NSGraphicsContext.restoreGraphicsState()
 let data=rep.representation(using:.png,properties:[:])!
 for name in names[size]! {try data.write(to:output.appendingPathComponent(name+".png"))}
}
print("Wordmark ink bounds: \(minX),\(minY)–\(maxX),\(maxY); safe transparent margins")
