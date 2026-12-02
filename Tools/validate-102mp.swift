import Foundation
import CoreGraphics
import ImageIO

// Independent decoded-JPEG samples against the generator's analytic signal.
// This development tool does not call PostEngine, its orientation map or Lanczos.
let reportFolder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let srgb=CGColorSpace(name:CGColorSpace.sRGB)!,linear=CGColorSpace(name:CGColorSpace.extendedLinearSRGB)!
func encoded(_ value:Double)->Double {let v=max(0,value);return min(1,v<=0.0031308 ? 12.92*v:1.055*pow(v,1/2.4)-0.055)}
var checked=0,largestError=0
var results=[[String:Any]]()
for url in try FileManager.default.contentsOfDirectory(at:reportFolder,includingPropertiesForKeys:nil).filter({$0.pathExtension=="json"}).sorted(by:{$0.path<$1.path}) {
    guard let report=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as? [String:Any],let runs=report["runs"] as? [[String:Any]] else{continue}
    for run in runs {
        guard let path=run["output"] as? String,let manifest=run["manifest"] as? [String:Any],let sourceName=manifest["sourceName"] as? String,
              let src=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil),let cg=CGImageSourceCreateImageAtIndex(src,0,nil) else{fatalError("missing/decode failure")}
        let w=cg.width,h=cg.height
        guard w==manifest["width"] as? Int,h==manifest["height"] as? Int else{fatalError("dimension mismatch")}
        let sourceSpace=CGColorSpace(name:sourceName.contains("AdobeRGB") ? CGColorSpace.adobeRGB1998:(sourceName.contains("sRGB") ? CGColorSpace.sRGB:CGColorSpace.displayP3))!
        let rotated=sourceName.contains("o6"),alpha=sourceName.contains("alpha")
        let ow=rotated ? 8500:12000,oh=rotated ? 12000:8500
        var rgba=[UInt8](repeating:0,count:w*h*4)
        rgba.withUnsafeMutableBytes{buffer in let ctx=CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:srgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!;ctx.setRenderingIntent(.relativeColorimetric);ctx.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))}
        var maxError=0
        for fy in [0.1,0.25,0.5,0.75,0.9] {for fx in [0.1,0.25,0.5,0.75,0.9] {
            let x=min(w-1,Int(Double(w)*fx)),y=min(h-1,Int(Double(h)*fy))
            let ox=(Double(x)+0.5)*Double(ow)/Double(w)-0.5,oy=(Double(y)+0.5)*Double(oh)/Double(h)-0.5
            let sx=rotated ? oy:ox,sy=rotated ? 8499-ox:oy
            let a=sx/11999,b=sy/8499,wave=sin(a*160)*cos(b*180)*0.04
            let raw=[0.08+0.82*a+wave,0.08+0.82*b+wave,0.15+0.65*(1-a)*b-wave].map{floor(max(0,min(1,$0))*65535)/65535}
            let colour=CGColor(colorSpace:sourceSpace,components:[raw[0],raw[1],raw[2],1])!.converted(to:linear,intent:.relativeColorimetric,options:nil)!
            let c=colour.components!,opacity=alpha ? (sx<4000 ? 0.0:(sx<8000 ? 32768.0/65535:1)):1
            for channel in 0..<3 {
                let expected=Int((encoded(Double(c[channel])*opacity+1-opacity)*255).rounded())
                maxError=max(maxError,abs(Int(rgba[(y*w+x)*4+channel])-expected))
            }
        }}
        guard maxError<=4 else{fatalError("Colour/orientation/alpha mismatch: \(sourceName), max RGB8 error \(maxError)")}
        largestError=max(largestError,maxError);checked+=1
        results.append(["output":URL(fileURLWithPath:path).lastPathComponent,"samples":25,"maximumRGB8Error":maxError,"width":w,"height":h])
    }
}
guard checked>0 else{fatalError("No reports")}
let result:[String:Any]=["checkedOutputs":checked,"largestRGB8Error":largestError,"tolerance":4,"checks":results]
let data=try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys])
try data.write(to:reportFolder.appendingPathComponent("validation-colour.json"),options:.atomic)
print("Validated \(checked) decoded JPEGs, 25 samples each; max RGB8 error \(largestError), tolerance 4")
