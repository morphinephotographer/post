import Foundation
import CoreGraphics

// A single-strip, uncompressed, little-endian classic TIFF, streamed by rows.
// Numeric content is synthetic; no photographs are accessed.
let args=CommandLine.arguments
if args.count<2 {fputs("Usage: generator DESTINATION [p3|srgb|adobe] [orientation 1...8] [opaque|alpha]\n",stderr);exit(2)}
let destination=URL(fileURLWithPath:args[1])
let profileName=args.count>2 ? args[2]:"p3"
let orientation=args.count>3 ? Int(args[3]) ?? 1:1
let alpha=args.count>4 && args[4]=="alpha"
guard (1...8).contains(orientation),["p3","srgb","adobe"].contains(profileName) else {exit(2)}
let colourName:CFString=profileName=="adobe" ? CGColorSpace.adobeRGB1998:(profileName=="srgb" ? CGColorSpace.sRGB:CGColorSpace.displayP3)
guard let profile=CGColorSpace(name:colourName)?.copyICCData() as Data? else {fatalError("ICC unavailable")}
let width=12000,height=8500,samples=4,bytesPerPixel=8
struct Tag {let number:UInt16;let type:UInt16;let count:UInt32;let value:UInt32}
let tagCount=14
let bitsOffset=8+2+tagCount*12+4
let formatsOffset=bitsOffset+8,profileOffset=formatsOffset+8
let pixelsOffset=(profileOffset+profile.count+15)/16*16
let tags:[Tag]=[
    Tag(number:256,type:4,count:1,value:UInt32(width)),Tag(number:257,type:4,count:1,value:UInt32(height)),
    Tag(number:258,type:3,count:4,value:UInt32(bitsOffset)),Tag(number:259,type:3,count:1,value:1),
    Tag(number:262,type:3,count:1,value:2),Tag(number:273,type:4,count:1,value:UInt32(pixelsOffset)),
    Tag(number:274,type:3,count:1,value:UInt32(orientation)),Tag(number:277,type:3,count:1,value:4),
    Tag(number:278,type:4,count:1,value:UInt32(height)),Tag(number:279,type:4,count:1,value:UInt32(width*height*bytesPerPixel)),
    Tag(number:284,type:3,count:1,value:1),Tag(number:338,type:3,count:1,value:2),
    Tag(number:339,type:3,count:4,value:UInt32(formatsOffset)),Tag(number:34675,type:7,count:UInt32(profile.count),value:UInt32(profileOffset))
]
var header=Data([73,73,42,0,8,0,0,0])
func append16(_ value:UInt16){header.append(UInt8(value&255));header.append(UInt8(value>>8))}
func append32(_ value:UInt32){for shift in stride(from:0,to:32,by:8){header.append(UInt8((value>>UInt32(shift))&255))}}
append16(UInt16(tags.count))
for tag in tags{append16(tag.number);append16(tag.type);append32(tag.count);append32(tag.value)}
append32(0)
for _ in 0..<samples{append16(16)}
for _ in 0..<samples{append16(1)}
header.append(profile);header.append(Data(repeating:0,count:pixelsOffset-header.count))
try FileManager.default.createDirectory(at:destination.deletingLastPathComponent(),withIntermediateDirectories:true)
guard FileManager.default.createFile(atPath:destination.path,contents:nil) else{fatalError("create failed")}
let handle=try FileHandle(forWritingTo:destination);defer{try? handle.close()}
try handle.write(contentsOf:header)
let xs=(0..<width).map{Double($0)/Double(width-1)},waves=(0..<width).map{sin(Double($0)/Double(width-1)*160)}
var row=[UInt16](repeating:65535,count:width*samples)
let start=Date()
func code(_ value:Double)->UInt16{UInt16(max(0,min(65535,value*65535)))}
for y in 0..<height {
    let fy=Double(y)/Double(height-1),waveY=cos(fy*180)*0.04
    for x in 0..<width {
        let fx=xs[x],wave=waves[x]*waveY,p=x*samples
        row[p]=code(0.08+0.82*fx+wave)
        row[p+1]=code(0.08+0.82*fy+wave)
        row[p+2]=code(0.15+0.65*(1-fx)*fy-wave)
        row[p+3]=alpha ? (x<width/3 ? 0:(x<2*width/3 ? 32768:65535)):65535
    }
    try row.withUnsafeBytes{try handle.write(contentsOf:Data($0))}
}
try handle.synchronize()
print("Generated \(width)×\(height), 102000000 pixels, RGB16+alpha, \(profileName), orientation=\(orientation), alpha=\(alpha), seconds=\(Date().timeIntervalSince(start))")
print(destination.path)
