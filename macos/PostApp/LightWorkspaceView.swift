import SwiftUI
import PostWorkspace
import PostEngine
import UniformTypeIdentifiers

struct LightWorkspaceView:View {
    @EnvironmentObject var model:AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page:Page = .home
    @State private var targeted=false
    @State private var showSize=false
    @State private var showQueueError=false
    private enum Page {case home,queue,resolution,settings,advanced}
    private var active:QueueEntry? {model.workspace.queue.first {$0.status == .processing}}
    private var previewRow:QueueEntry? {active ?? model.workspace.queue.last}
    private var original:Int64 {model.fileSizes.values.reduce(0) {$0+$1.original}}
    private var exported:Int64 {model.fileSizes.values.reduce(0) {$0+$1.exported}}
    private func size(_ bytes:Int64)->String {ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)}
    var body:some View {
        VStack(spacing:0) {
            PostWindowHeader(title:pageTitle,back:page == .home ? nil:{
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.2)) {page = page == .advanced ? .settings:.home}
            })
            Group {
                switch page {
                case .home:home
                case .queue:queue
                case .resolution:resolution
                case .settings:compactSettings
                case .advanced:ScrollView {CompactAdvancedSettingsPanel().padding(.horizontal,24).padding(.top,8).padding(.bottom,12)}
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            Divider().overlay(.white.opacity(0.5))
            HStack(spacing:0) {
                navigation("house.fill",L("Home"),target:.home)
                navigation("photo.stack",L("Queue"),target:.queue)
                Button(action:compress) {
                    Image(systemName:"arrow.down.right.and.arrow.up.left").symbolEffect(.pulse,options:.repeating,isActive:model.isBusy && !reduceMotion).font(.system(size:25,weight:.medium)).foregroundStyle(.white).frame(width:68,height:68).background(.black,in:Circle()).shadow(color:.black.opacity(0.12),radius:14,y:8)
                }.buttonStyle(.plain).frame(maxWidth:.infinity).disabled(model.invalidDraft).accessibilityLabel(model.isBusy ? L("Compression in progress"):L("Start compression")).help(L("Start compression"))
                Button {showSize.toggle()} label: {
                    VStack(spacing:6) {Image(systemName:"aspectratio").font(.system(size:22,weight:.regular)).frame(width:28,height:28).padding(8).background(showSize ? Color(white:0.96):.white,in:RoundedRectangle(cornerRadius:14)).shadow(color:.black.opacity(0.12),radius:14,y:9);Text(L("Size")).font(.system(size:11))}.foregroundStyle(showSize ? Color.black:Color(white:0.58)).frame(maxWidth:.infinity)
                }.buttonStyle(.plain)
                    .anchorPreference(key:SizeButtonAnchor.self,value:.bounds) { $0 }
                navigation("slider.horizontal.3",L("Settings"),target:.settings)
            }.padding(.horizontal,16).padding(.top,14).padding(.bottom,20)
        }.frame(width:440,height:470).foregroundStyle(Color(white:0.08)).background {
            LinearGradient(colors:[.white,Color(white:0.94)],startPoint:.topLeading,endPoint:.bottomTrailing)
        }.overlayPreferenceValue(SizeButtonAnchor.self) {anchor in
            if showSize,let anchor {
                GeometryReader {geometry in
                    let button=geometry[anchor]
                    let cardWidth:CGFloat=270
                    let left=min(max(button.midX-cardWidth/2,24),geometry.size.width-cardWidth-24)
                    ZStack(alignment:.bottomLeading) {
                        Color.black.opacity(0.06).onTapGesture {showSize=false}
                        sizeMenu.clipShape(RoundedRectangle(cornerRadius:24))
                            .overlay(alignment:.topTrailing) {
                                Button {showSize=false} label: {Image(systemName:"xmark").font(.system(size:12,weight:.medium)).frame(width:28,height:28)}.buttonStyle(.plain).padding(8).accessibilityLabel(L("Close photo width"))
                            }
                            .overlay(alignment:.bottomLeading) {
                                SizeMenuPointer().fill(Color(white:0.97)).frame(width:18,height:9)
                                    .offset(x:button.midX-left-9,y:8)
                            }
                            .shadow(color:.black.opacity(0.10),radius:16,y:8)
                            .padding(.leading,left)
                            .padding(.bottom,geometry.size.height-button.minY+22)
                    }.onExitCommand {showSize=false}
                }
            }
        }.clipShape(RoundedRectangle(cornerRadius:48)).preferredColorScheme(.light)
            .background(CompactWindowHost(simple:true))
            .onDrop(of:[UTType.fileURL],isTargeted:$targeted,perform:receive)
            .alert(L("Photos skipped"),isPresented:Binding(get:{model.importWarning != nil},set:{if !$0 {model.importWarning=nil}})) {
                Button("OK") {model.importWarning=nil}
            } message: {Text(model.importWarning ?? "")}
            .task(id:model.finished) {await model.refreshFileSizes()}
            .task(id:previewRow?.id) {if let row=previewRow {model.loadThumbnail(row)}}
    }
    private var pageTitle:String {
        switch page {
        case .home:return "post."
        case .queue:return L("Queue")
        case .resolution:return L("Photo size")
        case .settings:return L("Settings")
        case .advanced:return L("Advanced settings")
        }
    }
    private var homeTitle:String {
        if model.isBusy {return L("Compressing photos")}
        if model.workspace.queue.isEmpty {return L("Drop your photos here")}
        if model.waiting > 0 {return L("Ready to compress")}
        return model.finished == model.workspace.queue.count ? L("Your photos are ready"):L("Processing finished")
    }
    private var homeCaption:String {
        if model.isBusy {return L("Drop more photos to add to this batch")}
        if model.workspace.queue.isEmpty {return L("Optimize your photos for Instagram.")}
        if model.waiting > 0 {return String(format:L("%d photos waiting · %d px"),model.waiting,model.settings.width)}
        let failed=model.workspace.queue.count-model.finished
        let summary=failed == 0 ? String(format:L("%d photos saved as JPEG"),model.finished):String(format:L("%d saved · %d need attention in Queue"),model.finished,failed)
        guard original > 0 else {return summary}
        let change=original >= exported ? String(format:L("%.0f%% smaller"),(1-Double(exported)/Double(original))*100):String(format:L("%.0f%% larger"),(Double(exported)/Double(original)-1)*100)
        return "\(summary)\n\(size(original)) → \(size(exported)) · \(change)"
    }
    private var home:some View {
        VStack(spacing:7) {
            Button(action:model.chooseFiles) {
                PhotoCompressionIllustration(row:previewRow,images:model.thumbnails,busy:model.isBusy,progress:active?.progress ?? 0,reduceMotion:reduceMotion)
                    .frame(width:220,height:166)
            }.buttonStyle(.plain).accessibilityLabel(L("Add photos for compression"))
            Text(homeTitle).font(.system(size:22,weight:.semibold)).tracking(-0.5)
            Text(homeCaption).font(.system(size:13)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2).frame(height:32,alignment:.top).padding(.horizontal,20)
            if model.isBusy {
                ProgressView(value:model.workspace.overallProgress,total:1)
                    .tint(.black).frame(width:260).accessibilityLabel(L("Overall photo processing"))
                Text("\(Int(model.workspace.overallProgress*100))%")
                    .font(.system(size:12,weight:.medium)).monospacedDigit()
            }
            HStack(spacing:12) {
            if model.finished > 0 && !model.isBusy {
                Button {
                    let outputs=model.workspace.queue.compactMap {$0.result?.output}
                    NSWorkspace.shared.activateFileViewerSelecting(outputs)
                } label: {
                    Label(L("Open compressed photos"),systemImage:"folder").font(.system(size:12,weight:.medium))
                        .padding(.horizontal,15).padding(.vertical,8).background(.white,in:Capsule())
                }.buttonStyle(.plain)
            }
            if model.error != nil {Button(L("View error details")) {page = .queue}.font(.caption).buttonStyle(.plain)}
            }
        }.padding(.top,20).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
            .background {HomeBackdropPattern()}
            .background {if targeted {RoundedRectangle(cornerRadius:32).fill(Color.yellow.opacity(0.07)).padding(12)}}
    }
    private var queue:some View {
        VStack(spacing:0) {
            if model.workspace.queue.isEmpty {
                VStack(spacing:7) {
                    queueIllustration
                    Text(L("No photos in queue")).font(.system(size:22,weight:.semibold)).tracking(-0.5)
                    Text(L("Your next batch starts here.")).font(.system(size:13)).foregroundStyle(.secondary)
                        .frame(height:32,alignment:.top)
                }.padding(.top,20).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:7) {
                        ForEach(model.workspace.queue) {row in
                            QueueRow(row:row).padding(12).background(.white,in:RoundedRectangle(cornerRadius:20))
                        }
                        Button(L("Add photos"),action:model.chooseFiles).buttonStyle(.plain)
                        if model.isBusy {Button(L("Cancel processing"),action:model.cancelAll)}
                    }.padding(.horizontal,24).padding(.top,20).padding(.bottom,12)
                }
            }
            if !model.workspace.queue.isEmpty {
                Button(L("Clear queue"),role:.destructive,action:model.clearQueue)
                    .buttonStyle(.plain).font(.system(size:12,weight:.medium)).padding(8)
                    .help(L("Cancel remaining work and clear the list. Saved photos stay on disk."))
            }
            if let error=model.error {
                Button(L("View error details")) {showQueueError=true}.font(.caption).buttonStyle(.plain).help(error).padding(8)
            }
        }.background(alignment:.top) {
            if !model.workspace.queue.isEmpty {
                QueueIllustration().frame(width:220,height:166).padding(.top,20)
                    .opacity(0.12).allowsHitTesting(false).accessibilityHidden(true)
            }
        }.background {HomeBackdropPattern()}
            .alert(L("Details"),isPresented:$showQueueError) {Button("OK",role:.cancel) {}} message: {Text(model.error ?? "")}
    }
    private var queueIllustration:some View {
        Button(action:model.chooseFiles) {
            QueueIllustration().frame(width:220,height:166)
        }.buttonStyle(.plain).accessibilityLabel(L("Add photos to queue"))
    }
    private var sizeMenu:some View {
        VStack(alignment:.leading,spacing:12) {
            Text(L("Photo width")).font(.system(size:18,weight:.semibold)).tracking(-0.3)
            Text(L("Choose the width of your JPEG photos.")).font(.system(size:12)).foregroundStyle(.secondary)
            VStack(spacing:6) {
                ForEach([1080,1440,3072],id:\.self) {width in
                    Button {var settings=model.settings;settings.width=width;model.commit(settings);showSize=false} label: {
                        HStack(spacing:12) {
                            Image(systemName:"photo").font(.system(size:18)).foregroundStyle(.secondary)
                            VStack(alignment:.leading,spacing:2) {
                                Text(verbatim:"\(width) px").font(.system(size:14,weight:.semibold))
                                Text(width == 1080 ? L("Recommended starting point"):width == 1440 ? L("Larger output"):L("Experimental")).font(.system(size:11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName:model.settings.width == width ? "checkmark.circle.fill":"circle").foregroundStyle(model.settings.width == width ? Color.black:Color.black.opacity(0.15))
                        }.padding(12).background(model.settings.width == width ? Color.black.opacity(0.055):.white,in:RoundedRectangle(cornerRadius:16))
                    }.buttonStyle(.plain)
                }
            }
        }.padding(18).frame(width:270).background(Color(white:0.97)).preferredColorScheme(.light)
    }
    private var compactSettings:some View {
        VStack(alignment:.leading,spacing:8) {
            LightSettingsPanel(onChooseWidth:{showSize=true},onAdvanced:{
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.2)) {page = .advanced}
            })
            Spacer(minLength:0)
        }.padding(.horizontal,24).padding(.top,8)
    }
    private var resolution:some View {
        VStack(spacing:16) {
            Text(L("Choose the output width")).font(.callout).foregroundStyle(.secondary)
            ForEach([1080,1440,3072],id:\.self) {width in
                Button {var settings=model.settings;settings.width=width;model.commit(settings)} label: {
                    HStack {Text(verbatim:"\(width) px");Spacer();if model.settings.width == width {Image(systemName:"checkmark")}}
                        .padding(14).background(.white,in:RoundedRectangle(cornerRadius:18))
                }.buttonStyle(.plain)
            }
            Text(L("3072 px is experimental.")).font(.caption).foregroundStyle(.secondary)
        }.padding(28)
    }
    private func navigation(_ symbol:String,_ title:String,target:Page)->some View {
        Button {withAnimation(reduceMotion ? nil:.easeInOut(duration:0.2)) {page=target}} label: {
            VStack(spacing:6) {Image(systemName:symbol).font(.system(size:22,weight:.regular)).symbolRenderingMode(.hierarchical).frame(width:28,height:28).padding(8).background(page == target ? Color(white:0.96):.white,in:RoundedRectangle(cornerRadius:14)).shadow(color:.black.opacity(0.12),radius:14,y:9);Text(title).font(.system(size:11))}.foregroundStyle(page == target ? Color.black:Color(white:0.58)).frame(maxWidth:.infinity)
        }.buttonStyle(.plain)
    }
    private func compress() {
        guard !model.isBusy else{return}
        if model.workspace.queue.isEmpty {model.chooseFiles();return}
        if !model.workspace.exportBesideSources && model.workspace.destination == nil {model.chooseDestination()}
        page = .home
        model.exportPending()
    }
    private func receive(_ providers:[NSItemProvider])->Bool {
        let group=DispatchGroup(),collector=DropCollector()
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter();provider.loadItem(forTypeIdentifier:UTType.fileURL.identifier,options:nil) {item,_ in
                defer {group.leave()}
                if let data=item as? Data,let url=URL(dataRepresentation:data,relativeTo:nil) {collector.append(url)}
                else if let url=item as? URL {collector.append(url)}
            }
        }
        group.notify(queue:.main) {model.add(collector.values);page = .home}
        return true
    }
}

// Shared native artwork keeps Home and Queue geometry and palette in sync.
private struct PhotoArtworkBackdrop:View {
    var body:some View {
        Circle().fill(RadialGradient(colors:[Color(red:1,green:0.91,blue:0.62),Color(red:1,green:0.97,blue:0.86)],center:.center,startRadius:5,endRadius:80))
            .frame(width:166,height:166)
            .overlay(Circle().stroke(.white.opacity(0.9),lineWidth:1.5))
            .shadow(color:Color(red:0.54,green:0.40,blue:0.16).opacity(0.15),radius:15,y:9)
    }
}
private struct PhotoArtworkCard:View {
    var image:NSImage? = nil
    var body:some View {
        RoundedRectangle(cornerRadius:12).fill(.white).frame(width:98,height:118)
            .overlay {
                if let image {Image(nsImage:image).resizable().scaledToFill().frame(width:86,height:94).clipped().clipShape(RoundedRectangle(cornerRadius:7)).offset(y:-4)}
                else {Image(systemName:"photo").font(.system(size:34,weight:.light)).foregroundStyle(Color(red:0.77,green:0.59,blue:0.22))}
            }.shadow(color:.black.opacity(0.12),radius:9,y:7)
    }
}
private struct QueueIllustration:View {
    var body:some View {
        ZStack {
            PhotoArtworkBackdrop()
            RoundedRectangle(cornerRadius:17).fill(Color(red:0.77,green:0.59,blue:0.22)).frame(width:150,height:58).offset(y:43)
            ForEach(0..<3) {i in
                PhotoArtworkCard()
                    .rotationEffect(.degrees(Double(i-1)*9))
                    .offset(x:CGFloat(i-1)*17,y:CGFloat(abs(i-1))*5-7)
            }
            // The front lip occludes the card bottoms, seating them inside the tray.
            UnevenRoundedRectangle(topLeadingRadius:7,bottomLeadingRadius:18,bottomTrailingRadius:18,topTrailingRadius:7)
                .fill(LinearGradient(colors:[Color(red:0.92,green:0.76,blue:0.39),Color(red:0.85,green:0.66,blue:0.25)],startPoint:.top,endPoint:.bottom))
                .frame(width:152,height:48)
                .overlay(alignment:.top) {RoundedRectangle(cornerRadius:2).fill(Color.white.opacity(0.55)).frame(height:3).padding(.horizontal,8)}
                .overlay {Capsule().fill(Color(red:0.63,green:0.46,blue:0.16).opacity(0.5)).frame(width:36,height:5)}
                .shadow(color:.black.opacity(0.12),radius:9,y:7).offset(y:53)
        }.frame(width:220,height:166).accessibilityHidden(true)
    }
}

private struct PhotoCompressionIllustration:View {
    var row:QueueEntry?
    var images:[UUID:NSImage]
    var busy:Bool
    var progress:Double
    var reduceMotion:Bool
    var body:some View {
        ZStack {
            PhotoArtworkBackdrop()
            ForEach(0..<3) {i in
                PhotoArtworkCard(image:row.flatMap {images[$0.id]})
                    .rotationEffect(.degrees(Double(i-1)*(busy ? 5:12)))
                    .scaleEffect(busy && !reduceMotion ? 1-progress*0.18:1)
                    .offset(x:CGFloat(i-1)*(busy ? 8:17),y:CGFloat(abs(i-1))*5)
            }
            Image(systemName:busy ? "arrow.down.right.and.arrow.up.left":"arrow.down").font(.system(size:18,weight:.semibold)).foregroundStyle(.white).frame(width:34,height:34).background(Color(red:0.85,green:0.66,blue:0.25),in:Circle()).offset(x:64,y:48)
        }.animation(reduceMotion ? nil:.easeInOut(duration:0.35),value:progress)
            .animation(reduceMotion ? nil:.easeInOut(duration:0.3),value:busy)
    }
}

// Static vector texture: no images, timers or interaction layer.
private struct HomeBackdropPattern:View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    var body:some View {
        Canvas {context,size in
            let pitch:CGFloat=38
            for row in -2...10 {
                for column in -2...14 where (row+column).isMultiple(of:2) {
                    let rect=CGRect(x:CGFloat(column)*pitch,y:CGFloat(row)*pitch,width:29,height:29)
                    context.fill(Path(roundedRect:rect,cornerRadius:9),with:.color(Color(white:0.60).opacity(0.10)))
                }
            }
        }
        .rotationEffect(.degrees(-12))
        .blur(radius:1.1)
        .mask {
            GeometryReader {geometry in
                RadialGradient(stops:[.init(color:.white.opacity(0.85),location:0),.init(color:.white.opacity(0.55),location:0.55),.init(color:.clear,location:1)],center:UnitPoint(x:0.5,y:0.32),startRadius:12,endRadius:geometry.size.width*0.58)
            }
        }
        .opacity(reduceTransparency || contrast == .increased ? 0:1)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SizeButtonAnchor:PreferenceKey {
    static var defaultValue:Anchor<CGRect>? {nil}
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?) {value=nextValue() ?? value}
}
private struct SizeMenuPointer:Shape {
    func path(in rect:CGRect)->Path {
        Path {path in
            path.move(to:CGPoint(x:rect.minX,y:rect.minY))
            path.addLine(to:CGPoint(x:rect.maxX,y:rect.minY))
            path.addQuadCurve(to:CGPoint(x:rect.midX+2,y:rect.maxY-1),control:CGPoint(x:rect.midX+5,y:rect.maxY-3))
            path.addQuadCurve(to:CGPoint(x:rect.midX-2,y:rect.maxY-1),control:CGPoint(x:rect.midX,y:rect.maxY+1))
            path.addLine(to:CGPoint(x:rect.minX,y:rect.minY))
            path.closeSubpath()
        }
    }
}

