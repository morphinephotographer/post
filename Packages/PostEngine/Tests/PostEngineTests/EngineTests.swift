import Testing
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit
import CPostJPEG
@testable import PostEngine

private func folder() throws -> URL {let u=FileManager.default.temporaryDirectory.appendingPathComponent("post-test-\(UUID().uuidString)",isDirectory:true);try FileManager.default.createDirectory(at:u,withIntermediateDirectories:true);return u}
private func image(width:Int=128,height:Int=96,space:CGColorSpace=CGColorSpace(name:CGColorSpace.sRGB)!,alpha:Bool=false)->CGImage {
    var b=[UInt8](repeating:0,count:width*height*4)
    for y in 0..<height {for x in 0..<width {let color:[[UInt8]]=[[220,30,40],[30,210,50],[30,50,220],[220,210,200]];let c=color[(y<height/2 ? 0:2)+(x<width/2 ? 0:1)];let p=(y*width+x)*4;for i in 0..<3{b[p+i]=alpha ? 0:c[i]};b[p+3]=alpha ? 0:255}}
    return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:CGDataProvider(data:Data(b) as CFData)!,decode:nil,shouldInterpolate:false,intent:.relativeColorimetric)!
}
private func write(_ cg:CGImage,to url:URL,orientation:Int=1,type:CFString=UTType.tiff.identifier as CFString) throws {
    let dst=CGImageDestinationCreateWithURL(url as CFURL,type,1,nil)!;CGImageDestinationAddImage(dst,cg,[kCGImagePropertyOrientation:orientation,kCGImagePropertyTIFFDictionary:[kCGImagePropertyTIFFOrientation:orientation]] as CFDictionary);#expect(CGImageDestinationFinalize(dst))
}
private func pixels(_ url:URL)->(Int,Int,[UInt8]) {
    let source=CGImageSourceCreateWithURL(url as CFURL,nil)!,cg=CGImageSourceCreateImageAtIndex(source,0,nil)!
    let w=cg.width,h=cg.height;var b=[UInt8](repeating:0,count:w*h*4)
    b.withUnsafeMutableBytes {bytes in let ctx=CGContext(data:bytes.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!;ctx.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))}
    return(w,h,b)
}
private func exported(_ input:URL,_ destination:URL,_ s:ProcessingSettings=ProcessingSettings())throws->ExportResult {try PostEngine.export(JobRequest(source:input,destination:destination,settings:s))}
@Test func settingsValidationAndVersion() throws {
    var s=ProcessingSettings();let hash=try s.hash;#expect(hash == (try s.hash))
    s.width=2160;#expect(throws:PostError.self){try s.validated()};s.width=1080;s.anchorX = .nan;#expect(throws:PostError.self){try s.validated()}
    s.anchorX=0.5;s.schemaVersion=99;#expect(throws:PostError.self){try s.validated()}
}
@Test func geometryAndNoUpscale() throws {
    var s=ProcessingSettings();let p=try Geometry.make(width:600,height:800,settings:s);#expect(p.width==600);#expect(p.height==800)
    s.composition = .crop;s.ratio = .square;s.anchorX=1
    let c=try Geometry.make(width:2000,height:1000,settings:s);#expect(c.width==1000);#expect(c.height==1000);#expect(c.cropX==1000)
    s.composition = .pad;let pad=try Geometry.make(width:2000,height:1000,settings:s);#expect(pad.width==1080);#expect(pad.contentHeight==540);#expect(pad.offsetY==270)
    s.composition = .preserve;#expect(throws:PostError.self){try Geometry.make(width:1,height:32000,settings:s)}
}
@Test func realJPEGAndDeterminism() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let src=dir.appendingPathComponent("photo.tiff");try write(image(),to:src)
    let original=try Data(contentsOf:src);let a=try exported(src,dir),b=try exported(src,dir)
    let bytes=try Data(contentsOf:a.output);#expect(bytes == (try Data(contentsOf:b.output)));#expect(a.output != b.output)
    #expect(original == (try Data(contentsOf:src)));let sof=try JPEGInspection(data:bytes);#expect(sof.sampling==[17,17,17]);#expect(!sof.icc.isEmpty);#expect(!sof.hasEXIF);#expect(sof.width==128);#expect(sof.height==96)
    #expect(a.manifest.outputSHA256==b.manifest.outputSHA256)
    #expect(try FileManager.default.contentsOfDirectory(atPath:dir.path).filter{$0.hasPrefix(".post-")}.isEmpty)
}
@Test(arguments:1...8) func allEXIFOrientations(_ orientation:Int) throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let src=dir.appendingPathComponent("orientation.tiff");try write(image(),to:src,orientation:orientation)
    let info=try PostEngine.inspect(src);#expect(info.orientation==orientation)
    let result=try exported(src,dir);let(w,h,b)=pixels(result.output)
    #expect(w==(orientation>=5 ? 96:128));#expect(h==(orientation>=5 ? 128:96))
    let colors=[[220,30,40],[30,210,50],[30,50,220],[220,210,200]]
    let order=[[0,1,2,3],[1,0,3,2],[3,2,1,0],[2,3,0,1],[0,2,1,3],[2,0,3,1],[3,1,2,0],[1,3,0,2]][orientation-1]
    for q in 0..<4{let x=(q%2==0 ? w/4:3*w/4),y=(q<2 ? h/4:3*h/4);for c in 0..<3{#expect(abs(Int(b[(y*w+x)*4+c])-colors[order[q]][c])<=5,"orientation \(orientation), quadrant \(q), component \(c)")}}
}
@Test func transparencyIsFlattenedAgainstExplicitBackground() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let src=dir.appendingPathComponent("alpha.png");try write(image(alpha:true),to:src,type:UTType.png.identifier as CFString)
    var s=ProcessingSettings();s.background=RGBColor(r:0.4,g:0.6,b:0.8)
    let r=try exported(src,dir,s);let(_,_,b)=pixels(r.output)
    for c in 0..<3{#expect(abs(Int(b[c])-[102,153,204][c])<=3)}
}
@Test func colourConversionAgreesWithQuartzReference() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let src=dir.appendingPathComponent("p3.tiff")
    let cg=image(space:CGColorSpace(name:CGColorSpace.displayP3)!);try write(cg,to:src)
    let r=try exported(src,dir);let(w,h,b)=pixels(r.output)
    var ref=[UInt8](repeating:0,count:w*h*4)
    ref.withUnsafeMutableBytes { p in let context=CGContext(data:p.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!;context.setRenderingIntent(.relativeColorimetric);context.draw(cg,in:CGRect(x:0,y:0,width:w,height:h)) }
    for q in 0..<4{let x=q%2==0 ? w/4:3*w/4,y=q<2 ? h/4:3*h/4;for c in 0..<3{#expect(abs(Int(b[(y*w+x)*4+c])-Int(ref[(y*w+x)*4+c]))<=4)}}
}
@Test func cancellationAndExistingExportsSurvive() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let src=dir.appendingPathComponent("photo.tiff");try write(image(),to:src)
    let occupied=dir.appendingPathComponent("photo-post-128.jpg");let sentinel=Data("existing".utf8);try sentinel.write(to:occupied)
    let result=try exported(src,dir);#expect(result.output.lastPathComponent=="photo-post-128-2.jpg");#expect(try Data(contentsOf:occupied)==sentinel)
    let token=CancellationToken();token.cancel();#expect(throws:CancellationError.self){try PostEngine.export(JobRequest(source:src,destination:dir,settings:ProcessingSettings()),token:token)}
    let token2=CancellationToken();#expect(throws:CancellationError.self){try PostEngine.export(JobRequest(source:src,destination:dir,settings:ProcessingSettings()),token:token2,progress:{_,p in if p>=0.7{token2.cancel()}})}
    #expect(try FileManager.default.contentsOfDirectory(atPath:dir.path).filter{$0.hasPrefix(".post-")}.isEmpty)
}
@Test func simultaneousNoReplacePublication() async throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let src=dir.appendingPathComponent("shared.tiff")
    let payload=Data(repeating:97,count:4096)
    let urls=try await withThrowingTaskGroup(of:URL.self){group in for _ in 0..<12{group.addTask{try SafePublisher.publish(payload,source:src,destination:dir,width:1080,token:CancellationToken())}};var u=[URL]();for try await value in group{u.append(value)};return u}
    #expect(Set(urls).count==12);for u in urls{#expect(try Data(contentsOf:u)==payload)}
}
@Test func symlinkIsNeverReplaced() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let src=dir.appendingPathComponent("photo.tiff");try write(image(),to:src)
    let before=try Data(contentsOf:src),link=dir.appendingPathComponent("photo-post-128.jpg")
    try FileManager.default.createSymbolicLink(at:link,withDestinationURL:src)
    let r=try exported(src,dir);#expect(r.output != link);#expect(try Data(contentsOf:src)==before);#expect(try FileManager.default.destinationOfSymbolicLink(atPath:link.path)==src.path)
}
@Test func invalidProfileIsRejected() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let icc=Data(repeating:0,count:128),src=dir.appendingPathComponent("bad.jpg")
    let data=try PostEngine.encode(rgb:Array(repeating:128,count:16*16*3),width:16,height:16,quality:99,icc:icc);try data.write(to:src)
    #expect(throws:PostError.self){try PostEngine.inspect(src)}
}
@Test func corruptAndMultipageInputsRejected() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)};let bad=dir.appendingPathComponent("bad.png");try Data("broken".utf8).write(to:bad);#expect(throws:PostError.self){try PostEngine.inspect(bad)}
    do { _ = try PostEngine.inspect(bad);Issue.record("Corrupt image accepted") }
    catch let error as PostError {if case .decode = error {} else {Issue.record("Corrupt input should produce a read/decode error")}}
    let src=dir.appendingPathComponent("pages.tiff"),dst=CGImageDestinationCreateWithURL(src as CFURL,UTType.tiff.identifier as CFString,2,nil)!
    CGImageDestinationAddImage(dst,image(),nil);CGImageDestinationAddImage(dst,image(),nil);#expect(CGImageDestinationFinalize(dst));#expect(throws:PostError.self){try PostEngine.inspect(src)}
}
@Test func ditheringUsesStableSeed() {
    let values=[Float](repeating:0.18,count:4096*3)
    func quantize(_ seed:UInt64)->[UInt8]{var b=[UInt8](repeating:0,count:values.count);values.withUnsafeBufferPointer{s in b.withUnsafeMutableBufferPointer{post_quantize(s.baseAddress,$0.baseAddress,4096,0,1,seed)}};return b}
    #expect(quantize(42)==quantize(42));#expect(quantize(42) != quantize(43))
}
@Test func lanczosMatchesIndependentDoubleReference() {
    let sw=71,dw=19,sh=5
    var input=[Float](repeating:0,count:sw*sh*4)
    for y in 0..<sh{for x in 0..<sw{let p=(y*sw+x)*4;input[p]=Float(sin(Double(x)*0.7)*0.25+0.5);input[p+1]=input[p];input[p+2]=input[p];input[p+3]=1}}
    var output=[Float](repeating:0,count:dw*sh*3),bg:[Float]=[1,1,1]
    let token=CancellationToken()
    let code=input.withUnsafeBufferPointer{s in output.withUnsafeMutableBufferPointer{d in bg.withUnsafeBufferPointer{post_resize(s.baseAddress,Int32(sw),Int32(sh),d.baseAddress,Int32(dw),Int32(sh),0,0,Double(sw),Double(sh),0,0,Int32(dw),Int32(sh),$0.baseAddress,0,token.pointer)}}}
    #expect(code==0)
    func sinc(_ x:Double)->Double{abs(x)<1e-12 ? 1:sin(.pi*x)/(.pi*x)}
    for x in 0..<dw{let scale=Double(sw)/Double(dw),center=(Double(x)+0.5)*scale-0.5;var sum=0.0,v=0.0
        for sx in Int(ceil(center-3*scale))...Int(floor(center+3*scale)){let delta=(Double(sx)-center)/scale,w=abs(delta)>=3 ? 0:sinc(delta)*sinc(delta/3);sum+=w;v+=Double(input[min(sw-1,max(0,sx))*4])*w}
        #expect(abs(Double(output[(2*dw+x)*3])-v/sum)<0.000002)
    }
}
@Test func sixteenBitTIFFPreflightAndExport() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let w=256,h=16;var samples=[UInt16](repeating:0,count:w*h*4)
    for y in 0..<h{for x in 0..<w{for c in 0..<3{samples[(y*w+x)*4+c]=UInt16(x*257)};samples[(y*w+x)*4+3]=65535}}
    let data=samples.withUnsafeBytes{Data($0)},cg=CGImage(width:w,height:h,bitsPerComponent:16,bitsPerPixel:64,bytesPerRow:w*8,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:[.byteOrder16Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue)],provider:CGDataProvider(data:data as CFData)!,decode:nil,shouldInterpolate:false,intent:.relativeColorimetric)!
    let src=dir.appendingPathComponent("16bit.tiff");try write(cg,to:src);#expect(try PostEngine.inspect(src).depth==16)
    let r=try exported(src,dir);let(_,_,b)=pixels(r.output);for x in stride(from:8,to:248,by:16){#expect(abs(Int(b[(8*w+x)*4])-x)<=2)}
}
@Test func sixteenBitLowOrderPrecisionReachesFloatStage() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let w=128,h=8;var samples=[UInt16](repeating:0,count:w*h*4)
    for y in 0..<h{for x in 0..<w{for c in 0..<3{samples[(y*w+x)*4+c]=UInt16(32000+x)};samples[(y*w+x)*4+3]=65535}}
    let data=samples.withUnsafeBytes{Data($0)},cg=CGImage(width:w,height:h,bitsPerComponent:16,bitsPerPixel:64,bytesPerRow:w*8,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:[.byteOrder16Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue)],provider:CGDataProvider(data:data as CFData)!,decode:nil,shouldInterpolate:false,intent:.relativeColorimetric)!
    let src=dir.appendingPathComponent("sub8bit.tiff");try write(cg,to:src)
    let info=try PostEngine.inspect(src),profile=try Profiles.embedded(url:src,type:"public.tiff")
    let values=try PostEngine.decodedFloat(url:src,info:info,profile:profile)
    let row=(0..<w).map{values[(4*w+$0)*4]}
    #expect(Set(row).count==128)
    for x in 1..<w{#expect(row[x]>row[x-1])}
    let encoded=32064.0/65535,expected=pow((encoded+0.055)/1.055,2.4)
    #expect(abs(Double(row[64])-expected)<0.0001)
}
@Test func midWriteCancellationCleansOnlyOwnedTemporary() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let other=dir.appendingPathComponent(".post-unrelated.tmp");try Data("keep".utf8).write(to:other)
    let token=CancellationToken();token.cancel()
    #expect(throws:CancellationError.self){try SafePublisher.publish(Data(repeating:1,count:10000),source:dir.appendingPathComponent("a.tiff"),destination:dir,width:1080,token:token)}
    #expect(try FileManager.default.contentsOfDirectory(atPath:dir.path)==[".post-unrelated.tmp"])
}
@Test func hundredItemBatchKeepsOriginalsAndBoundedFootprint() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    var inputs=[URL](),hashes=[Data]()
    for n in 0..<8{let src=dir.appendingPathComponent("fixture-\(n).tiff");try write(image(width:320,height:240),to:src,orientation:n+1);inputs.append(src);hashes.append(try Data(contentsOf:src))}
    var peaks=[UInt64]()
    for n in 0..<100{let r=try exported(inputs[n%inputs.count],dir);peaks.append(r.manifest.processPeakFootprintBytes)}
    for n in inputs.indices{#expect(try Data(contentsOf:inputs[n])==hashes[n])}
    #expect(try FileManager.default.contentsOfDirectory(atPath:dir.path).filter{$0.hasSuffix(".jpg")}.count==100)
    #expect(peaks.last!<800_000_000)
    print("BATCH_100 kernel physical-footprint peak: warm-up=\(peaks[9]), final=\(peaks[99]) bytes; fixture=320x240 RGB8 TIFF, 8 orientations")
}
@Test func missingICCPolicyIsExplicit() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let icc=CGColorSpace(name:CGColorSpace.sRGB)!.copyICCData()! as Data
    let original=try PostEngine.encode(rgb:Array(repeating:128,count:32*32*3),width:32,height:32,quality:99,icc:icc)
    var stripped=Data(original.prefix(2)),p=2
    while p+4<original.count {
        let marker=original[p+1]
        if marker==0xDA {stripped.append(original.suffix(from:p));break}
        let len=Int(original[p+2])*256+Int(original[p+3])
        if marker != 0xE2 {stripped.append(original.subdata(in:p..<p+2+len))};p+=2+len
    }
    let src=dir.appendingPathComponent("untagged.jpg");try stripped.write(to:src)
    var s=ProcessingSettings();s.missingProfile = .reject
    #expect(throws:PostError.self){try exported(src,dir,s)}
    s.missingProfile = .assumeSRGB;let r=try exported(src,dir,s)
    #expect(r.manifest.warnings.count==1);#expect(try JPEGInspection(data:Data(contentsOf:r.output)).icc==icc)
}
@Test func oversizedHeaderRejectedBeforeDecode() throws {
    let dir=try folder();defer{try? FileManager.default.removeItem(at:dir)}
    let url=dir.appendingPathComponent("oversized.png")
    // A valid highly compressible 12000×12000 gray1 PNG: only 18 MB to generate,
    // but 144 million source pixels. Preflight must reject without decoding it.
    let raw=[UInt8](repeating:0,count:1501*12000)
    var zipped=[UInt8](repeating:0,count:100000),zippedCount:UInt=100000
    let code=raw.withUnsafeBufferPointer{r in zipped.withUnsafeMutableBufferPointer{post_deflate(r.baseAddress,raw.count,$0.baseAddress,&zippedCount)}}
    #expect(code==0)
    func bigEndian(_ n:UInt32)->Data {Data([UInt8((n>>24)&255),UInt8((n>>16)&255),UInt8((n>>8)&255),UInt8(n&255)])}
    func chunk(_ name:String,_ payload:Data)->Data {
        var body=Data(name.utf8);body.append(payload)
        var crc:UInt32=0xffffffff
        for byte in body{crc ^= UInt32(byte);for _ in 0..<8{crc=(crc>>1) ^ (crc&1==1 ? 0xedb88320:0)}}
        var out=bigEndian(UInt32(payload.count));out.append(body);out.append(bigEndian(crc ^ 0xffffffff));return out
    }
    var ihdr=bigEndian(12000);ihdr.append(bigEndian(12000));ihdr.append(contentsOf:[1,0,0,0,0])
    var png=Data([137,80,78,71,13,10,26,10]);png.append(chunk("IHDR",ihdr));png.append(chunk("IDAT",Data(zipped.prefix(Int(zippedCount)))));png.append(chunk("IEND",Data()))
    try png.write(to:url)
    do {_=try PostEngine.inspect(url);Issue.record("Oversized PNG was admitted")}catch PostError.memory {}catch{Issue.record("Expected pre-decode memory rejection, got \(error)")}
}

@Test func repeatedBesideSourceExportsAndUnicodeNames() throws {
    let dir=try folder();defer {try? FileManager.default.removeItem(at:dir)}
    let destination=dir.appendingPathComponent("post.",isDirectory:true)
    let source=dir.appendingPathComponent("Съёмка №1 — beauty #50%.tiff")
    try write(image(),to:source)
    try SafePublisher.prepareDestination(destination)
    let first=try exported(source,destination)
    try SafePublisher.prepareDestination(destination)
    let second=try exported(source,destination)
    #expect(first.output != second.output)
    #expect(first.output.lastPathComponent == "Съёмка №1 — beauty #50%-post-128.jpg")
    #expect(try Data(contentsOf:first.output)==Data(contentsOf:second.output))
    let blocked=dir.appendingPathComponent("occupied")
    try Data("keep".utf8).write(to:blocked)
    #expect(throws:(any Error).self) {try SafePublisher.prepareDestination(blocked)}
    #expect(try Data(contentsOf:blocked)==Data("keep".utf8))
}

@Test func longOutputNamesReserveSpaceForCollisionSuffix() throws {
    let dir=try folder();defer {try? FileManager.default.removeItem(at:dir)}
    let source=dir.appendingPathComponent(String(repeating:"я",count:120)+".tiff")
    try write(image(),to:source)
    let first=try exported(source,dir),second=try exported(source,dir)
    #expect(first.output.lastPathComponent.utf8.count<=255)
    #expect(second.output.lastPathComponent.utf8.count<=255)
    #expect(first.output != second.output)
    #expect(try Data(contentsOf:first.output)==Data(contentsOf:second.output))
}
