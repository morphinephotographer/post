import Testing
import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers
import PostEngine
import PostWorkspace

@Test func modeSwitchDuringActiveExportKeepsJPEGBytesAndSnapshots() async throws {
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent("post-mode-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:dir)}
    let src=dir.appendingPathComponent("sample.tiff"),w=160,h=120
    var b=[UInt8](repeating:255,count:w*h*4)
    for y in 0..<h{for x in 0..<w{let p=(y*w+x)*4;b[p]=UInt8(x);b[p+1]=UInt8(y);b[p+2]=UInt8((x+y)%256)}}
    let cg=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:CGDataProvider(data:Data(b) as CFData)!,decode:nil,shouldInterpolate:false,intent:.relativeColorimetric)!
    let writer=CGImageDestinationCreateWithURL(src as CFURL,UTType.tiff.identifier as CFString,1,nil)!;CGImageDestinationAddImage(writer,cg,nil);#expect(CGImageDestinationFinalize(writer))
    var state=Workspace();state.destination=dir
    var s=ProcessingSettings();s.composition = .crop;s.ratio = .portrait;s.anchorX=0.22;s.anchorY=0.67;s.quality=96;s.dither=true;s.seed=722;s.domain = .encoded
    try state.commit(s);let ids=state.add([src]);try state.submit(ids);state.queue[0].status = .processing
    let request=state.queue[0].request!,reached=DispatchSemaphore(value:0),resume=DispatchSemaphore(value:0)
    let active=Task.detached{try PostEngine.export(request,progress:{_,p in if p==0.4{reached.signal();resume.wait()}})}
    let signalled=await Task.detached{syncWait(reached)}.value
    #expect(signalled)
    for mode in [PresentationMode.simple,.basic,.pro,.simple]{state.mode=mode;#expect(state.queue[0].request?.settings==s);#expect(state.queue[0].status == .processing);#expect(state.queue.count==1)}
    var next=s;next.quality=80;try state.commit(next);resume.signal()
    let actual=try await active.value,reference=try PostEngine.export(request)
    #expect(try Data(contentsOf:actual.output)==Data(contentsOf:reference.output))
    #expect(actual.manifest.settingsHash==reference.manifest.settingsHash)
    #expect(actual.manifest.settings.quality==96)
}

private func syncWait(_ semaphore:DispatchSemaphore)->Bool {semaphore.wait(timeout:.now()+20) == .success}
