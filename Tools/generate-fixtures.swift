import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let folder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
let large=CommandLine.arguments.contains("--large")
let width=large ? 6000:1800,height=large ? 4000:1350
var pixels=[UInt16](repeating:65535,count:width*height*4)
for y in 0..<height {for x in 0..<width {
    let p=(y*width+x)*4,fx=Double(x)/Double(width-1),fy=Double(y)/Double(height-1)
    let wave=sin(fx*160)*cos(fy*180)*0.04
    pixels[p]=UInt16(max(0,min(65535,(0.08+0.82*fx+wave)*65535)))
    pixels[p+1]=UInt16(max(0,min(65535,(0.08+0.82*fy+wave)*65535)))
    pixels[p+2]=UInt16(max(0,min(65535,(0.15+0.65*(1-fx)*fy-wave)*65535)))
}}
let bytes=pixels.withUnsafeBytes{Data($0)}
let cg=CGImage(width:width,height:height,bitsPerComponent:16,bitsPerPixel:64,bytesPerRow:width*8,space:CGColorSpace(name:CGColorSpace.displayP3)!,bitmapInfo:[.byteOrder16Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue)],provider:CGDataProvider(data:bytes as CFData)!,decode:nil,shouldInterpolate:false,intent:.relativeColorimetric)!
let url=folder.appendingPathComponent(large ? "synthetic-P3-24MP-16bit.tiff":"synthetic-P3-16bit.tiff")
let dst=CGImageDestinationCreateWithURL(url as CFURL,UTType.tiff.identifier as CFString,1,nil)!
CGImageDestinationAddImage(dst,cg,nil)
guard CGImageDestinationFinalize(dst) else{fatalError("TIFF encode failed")}
print(url.path)
