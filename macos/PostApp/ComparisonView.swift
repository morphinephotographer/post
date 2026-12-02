import SwiftUI
import AppKit
import CoreGraphics
import PostEngine
import PostWorkspace

private struct PreviewPair: @unchecked Sendable {let original:CGImage?;let prepared:CGImage?;let simulated:CGImage?}
struct ComparisonView:View {
    @EnvironmentObject var model:AppModel
    let row:QueueEntry
    @State private var original:NSImage?
    @State private var prepared:NSImage?
    @State private var simulated:NSImage?
    @State private var simulation=false
    @State private var zoom=1.0
    @State private var previewError:String?
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("Сравнение").font(.caption.bold());Spacer()
                Toggle("Симуляция",isOn:$simulation).toggleStyle(.checkbox).font(.caption).disabled(simulated == nil)
                Picker("Масштаб превью",selection:$zoom){Text("Вписать").tag(1.0);Text("2×").tag(2.0);Text("4×").tag(4.0)}.labelsHidden().frame(width:100)
            }
            if row.result != nil {
                GeometryReader { g in
                    ScrollView([.horizontal,.vertical]) {
                        HStack(alignment:.top,spacing:12){pane(original,label:"Исходник",width:max(80,(g.size.width-16)/2)*zoom,height:max(80,g.size.height-10)*zoom);pane(simulation ? simulated:prepared,label:simulation ? "Симуляция v1 · Q75":"Готовый JPEG",width:max(80,(g.size.width-16)/2)*zoom,height:max(80,g.size.height-10)*zoom)}
                    }.background(Color.primary.opacity(0.025),in:RoundedRectangle(cornerRadius:8))
                }
                if simulation {Text("Approximation — Instagram processing varies. Отдельное повторное сжатие превью Q75 / 4:4:4; экспорт не меняется.").font(.system(size:9)).foregroundStyle(Color.accent)}
                Text("Превью до 1200 px; масштаб относится к превью. Исходник показан целиком, JPEG — с применённой композицией. Точное сравнение пикселей пока недоступно.").font(.system(size:9)).foregroundStyle(.secondary)
                if let m=row.result?.manifest {Text("\(m.width) × \(m.height) · Q\(m.settings.quality) · 4:4:4 · sRGB · \(m.outputSHA256.prefix(12))").font(.system(size:9,design:.monospaced)).foregroundStyle(.secondary).textSelection(.enabled)}
            } else {Text("После экспорта здесь появятся исходник и декодированный JPEG.").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,maxHeight:.infinity)}
            if let previewError{Text(previewError).font(.caption2).foregroundStyle(Color.accent)}
        }.padding(14)
        .task(id:row.id.uuidString+(row.result?.output.path ?? "")) {await load()}
    }
    private func pane(_ image:NSImage?,label:String,width:Double,height:Double)->some View {
        VStack(spacing:4){Text(label).font(.system(size:9)).foregroundStyle(.secondary);if let image{Image(nsImage:image).resizable().scaledToFit().frame(width:width,height:max(40,height-26))}else{ProgressView().frame(width:width,height:max(40,height-26))}}
    }
    private func load() async {
        original=nil;prepared=nil;simulated=nil;previewError=nil
        guard let output=row.result?.output else{return}
        let source=row.source
        let pair=await PreviewService.shared.load(source:source,output:output)
        guard !Task.isCancelled else{return}
        if let a=pair.original{original=NSImage(cgImage:a,size:NSSize(width:a.width,height:a.height))}
        if let b=pair.prepared{prepared=NSImage(cgImage:b,size:NSSize(width:b.width,height:b.height))}
        if let c=pair.simulated{simulated=NSImage(cgImage:c,size:NSSize(width:c.width,height:c.height))}
        if original==nil || prepared==nil {previewError="Не удалось прочитать превью. Проверьте доступ к файлам."}
        else if simulated==nil {previewError="Имитация недоступна: не удалось подготовить превью. Готовый JPEG не изменён."}
    }
    nonisolated fileprivate static func simulate(_ image:CGImage)->Data? {
        let w=image.width,h=image.height,space=CGColorSpace(name:CGColorSpace.sRGB)!
        var rgba=[UInt8](repeating:0,count:w*h*4)
        let okay=rgba.withUnsafeMutableBytes { b -> Bool in
            guard let context=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
            context.draw(image,in:CGRect(x:0,y:0,width:w,height:h));return true
        }
        guard okay,let icc=space.copyICCData() as Data? else{return nil}
        var rgb=[UInt8](repeating:0,count:w*h*3)
        for i in 0..<w*h {for c in 0..<3{rgb[i*3+c]=rgba[i*4+c]}}
        return try? PostEngine.encode(rgb:rgb,width:w,height:h,quality:75,icc:icc)
    }
}

private actor PreviewService {
    static let shared=PreviewService()
    func load(source:URL,output:URL)->PreviewPair {
        guard !Task.isCancelled else{return PreviewPair(original:nil,prepared:nil,simulated:nil)}
        return autoreleasepool {
            let a=PreviewLoader.thumbnail(source,maximum:1200)
            guard !Task.isCancelled else{return PreviewPair(original:nil,prepared:nil,simulated:nil)}
            let b=PreviewLoader.thumbnail(output,maximum:1200)
            var simulated:CGImage?
            if !Task.isCancelled,let b,let data=ComparisonView.simulate(b),let provider=CGDataProvider(data:data as CFData) {
                simulated=CGImage(jpegDataProviderSource:provider,decode:nil,shouldInterpolate:true,intent:.relativeColorimetric)
            }
            return PreviewPair(original:a,prepared:b,simulated:simulated)
        }
    }
}
