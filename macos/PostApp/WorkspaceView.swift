import SwiftUI
import PostEngine
import PostWorkspace
import UniformTypeIdentifiers

struct WorkspaceView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openSettings) var openSettings
    @State private var hovering=false
    @State private var showExport=false
    @State private var showQueue=false
    @State private var processingOnly=false
    @State private var miniSettings=false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var ink:Color {scheme == .dark ? Color(white:0.96):Color(white:0.06)}
    private var milk:Color {scheme == .dark ? Color(white:0.18):Color.white}
    private var edge:Color {scheme == .dark ? .white.opacity(0.12):.white.opacity(0.9)}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var originalBytes:Int64 { model.fileSizes.values.reduce(0) {$0+$1.original} }
    private var exportBytes:Int64 { model.fileSizes.values.reduce(0) {$0+$1.exported} }
    private func bytes(_ value:Int64)->String {ByteCountFormatter.string(fromByteCount:value,countStyle:.file)}
    var body: some View {
        Group {
            if model.compactPresentation {launchDrop}
            else if showQueue { queueView }
            else if showExport { compactExport }

            else { dashboard }
        }
        .background(CompactWindowHost(simple:model.compactPresentation))
        .overlay(alignment:.topTrailing) {
            HStack(spacing:8) {
                Button {showExport=false;showQueue=false;model.compactPresentation.toggle()} label: {
                    Image(systemName:model.compactPresentation ? "arrow.up.left.and.arrow.down.right":"arrow.down.right.and.arrow.up.left").font(.system(size:14,weight:.medium)).frame(width:38,height:38)
                }.buttonStyle(.plain).background(.ultraThinMaterial,in:Circle()).overlay(Circle().stroke(edge,lineWidth:0.5))
                    .help(model.compactPresentation ? "Expand workspace":"Compact workspace")
                    .accessibilityLabel(model.compactPresentation ? "Expand workspace":"Compact workspace")
                closeControl
            }.padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius:model.compactPresentation ? 44:30))
        .background(Color.clear)
        .onDrop(of:[UTType.fileURL],isTargeted:$hovering,perform:receive)
        .animation(.easeInOut(duration:0.18),value:hovering)
    }
    private var launchDrop:some View {
        VStack(spacing:12) {
            HStack {Text("post.").font(.system(size:22,weight:.semibold));Spacer()}
                .frame(height:38).overlay {WindowDragHandle().padding(.trailing,92)}
            HStack(spacing:14) {
                ForEach([1080,1440,3072],id:\.self) {width in
                    Button {var settings=model.settings;settings.width=width;model.commit(settings)} label: {
                        Text(verbatim:"\(width)px").font(.system(size:16,weight:.medium)).padding(.horizontal,10).padding(.vertical,8)
                            .background(model.settings.width == width ? Color.primary.opacity(0.06):.clear,in:Capsule())
                    }.buttonStyle(.plain).foregroundStyle(model.settings.width == width ? .primary:.secondary)
                        .help(width == 3072 ? L("3072 px · Experimental"):"Output width")
                }
            }
            ZStack {
                VStack(spacing:8) {
                    VStack(alignment:.leading,spacing:12) {
                        HStack {
                            Text(model.workspace.queue.last?.source.lastPathComponent ?? "Original photos").font(.system(size:14,weight:.medium)).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            Button(action:model.chooseFiles) {Image(systemName:"plus")}.buttonStyle(.plain).accessibilityLabel(L("Add photos"))
                        }
                        HStack {
                            if model.workspace.queue.isEmpty {
                                Button(action:model.chooseFiles) {VStack(spacing:7) {Image(systemName:"photo.on.rectangle.angled").font(.title2);Text(hovering ? "Drop here":L("Add photos")).font(.caption)}.frame(width:130,height:60)}.buttonStyle(.plain).foregroundStyle(.secondary)
                            } else {Color.clear.frame(width:140,height:60)}
                            Spacer()
                            VStack(alignment:.trailing,spacing:8) {
                                miniByteBadge(originalBytes > 0 ? bytes(originalBytes):"—",symbol:"photo.stack")
                                Text("\(model.workspace.queue.count) photos").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }.padding(18).frame(height:130).frame(maxWidth:.infinity).background(miniCardSurface,in:RoundedRectangle(cornerRadius:30))
                    VStack(alignment:.leading,spacing:10) {
                        Text("Compressed").font(.system(size:14,weight:.medium)).foregroundStyle(.secondary)
                        HStack {
                            Text(originalBytes > 0 ? String(format:"%+.1f%%",(Double(exportBytes)/Double(originalBytes)-1)*100):"—")
                                .font(.system(size:32,weight:.medium)).monospacedDigit().contentTransition(.numericText())
                            Spacer()
                            miniByteBadge(originalBytes > 0 ? bytes(exportBytes):"—",symbol:"checkmark")
                        }
                        HStack {
                            Color.clear.frame(width:100,height:18)
                            Spacer()
                            Text(activeRows.first.map {"\(Int($0.progress*100))% · \($0.message)"} ?? "\(model.finished) ready")
                                .font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }.padding(18).frame(height:130).frame(maxWidth:.infinity).background(miniCardSurface,in:RoundedRectangle(cornerRadius:30))
                }
                miniTransferPhotos.allowsHitTesting(false)
                Image(systemName:"chevron.down").font(.system(size:16,weight:.medium)).frame(width:38,height:38)
                    .background(miniCardSurface,in:Circle()).overlay(Circle().stroke(Color.primary.opacity(0.04),lineWidth:3))
            }.frame(height:268)
            Button {
                if model.workspace.destination == nil {model.chooseDestination()}
                model.exportPending()
            } label: {
                Text("COMPRESS").font(.system(size:16,weight:.semibold)).frame(maxWidth:.infinity).frame(height:48)
                    .foregroundStyle(scheme == .dark ? .black:.white).background(scheme == .dark ? Color.white:Color.black,in:Capsule())
            }.buttonStyle(.plain).disabled(model.waiting == 0 || model.invalidDraft)
            HStack {
                Button {miniSettings=true} label: {Label(L("Settings"),systemImage:"slider.horizontal.2.square")}
                Spacer()
                if let error=model.error {Button("View error") {miniSettings=true}.help(error)}
                else {Text("Local photo compression").foregroundStyle(.secondary)}
            }.buttonStyle(.plain).font(.system(size:10))
        }.padding(18).foregroundStyle(ink)
            .background((scheme == .dark ? Color(white:0.12):Color(white:0.94)).clipShape(RoundedRectangle(cornerRadius:44)))
            .popover(isPresented:$miniSettings) {
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        HStack {Text("Compression settings").font(.headline);Spacer();Button("Done") {miniSettings=false}}
                        SettingsControls(pro:true)
                        Button(action:model.chooseDestination) {Label(model.workspace.destination?.lastPathComponent ?? L("Choose export folder"),systemImage:"folder")}
                        if let error=model.error {Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}
                    }.padding(18)
                }.frame(width:340,height:440)
            }
            .task(id:model.finished) {await model.refreshFileSizes()}
    }
    private var miniCardSurface:Color {scheme == .dark ? Color(white:0.18):.white}
    private func miniByteBadge(_ title:String,symbol:String)->some View {
        HStack(spacing:7) {
            Image(systemName:symbol).font(.system(size:12,weight:.medium)).foregroundStyle(.purple).frame(width:25,height:25).background(Color.purple.opacity(0.1),in:Circle())
            Text(title).font(.system(size:17,weight:.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.padding(5).padding(.trailing,8).background(miniCardSurface,in:Capsule()).overlay(Capsule().stroke(Color.primary.opacity(0.06),lineWidth:1))
    }
    private var miniTransferPhotos:some View {
        let rows=Array(model.workspace.queue.filter {$0.status != .completed}.prefix(3)) + Array(model.workspace.queue.filter {$0.status == .completed}.suffix(3))
        return ZStack {
            ForEach(Array(rows.enumerated()),id:\.element.id) {index,row in
                let complete=row.status == .completed
                Group {
                    if let image=model.thumbnails[row.id] {Image(nsImage:image).resizable().scaledToFill()}
                    else {Image(systemName:"photo").frame(maxWidth:.infinity,maxHeight:.infinity).background(miniCardSurface)}
                }.frame(width:64,height:78).clipShape(RoundedRectangle(cornerRadius:6))
                    .overlay(RoundedRectangle(cornerRadius:6).stroke(.white.opacity(0.7),lineWidth:1))
                    .scaleEffect(complete ? 0.45:1-CGFloat(index%3)*0.12)
                    .offset(x:-120+CGFloat(index%3)*24,y:complete ? 102:-48+CGFloat(index%3)*4)
                    .zIndex(Double(3-index%3))
                    .task {model.loadThumbnail(row)}
            }
        }.animation(reduceMotion ? nil:.easeInOut(duration:0.5),value:model.finished)
    }
    private var simple: some View {
        VStack(spacing:18) {
            Spacer(minLength:12)
            DropArea(hovering:hovering,compact:false,action:model.chooseFiles)
            if model.isBusy {
                ProgressView().controlSize(.small)
                Text(model.workspace.queue.first(where:{$0.status == .processing})?.message ?? "Обработка").font(.caption).foregroundStyle(.secondary)
            } else if let feedback=model.feedback {Text(feedback).font(.caption).foregroundStyle(.secondary).lineLimit(3)}
            if let error=model.error {Button {openSettings()} label:{Label(error,systemImage:"exclamationmark.circle")}.buttonStyle(.plain).font(.caption).foregroundStyle(Color.accent).padding(.horizontal,24)}
            Spacer(minLength:12)
        }.padding(24).padding(.top,28).background(windowSurface)
    }
    private var dashboard: some View {
        VStack(spacing:0) {
            HStack {
                HStack(alignment:.firstTextBaseline,spacing:10) {
                    Text("post.").font(.system(size:30,weight:.semibold))
                    Text("Instagram Photo Optimizer").font(.system(size:11,weight:.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Color.clear.frame(width:84,height:38)

            }
            .overlay {WindowDragHandle().padding(.trailing,92)}
            .padding(.bottom,18)
            VStack(spacing:0) {
                HStack(alignment:.center) {
                    VStack(alignment:.leading,spacing:8) {
                        HStack(spacing:0) {
                            ForEach([1080,1440,3072],id:\.self) {width in
                                Button {var settings=model.settings;settings.width=width;model.commit(settings)} label: {
                                    Text(verbatim:"\(width) px").font(.system(size:12,weight:.medium)).padding(.horizontal,9).padding(.vertical,8)
                                        .background(model.settings.width == width ? milk.opacity(0.8):.clear,in:Capsule())
                                }.buttonStyle(.plain).help(width == 3072 ? "Experimental · 3072 px":String(width)+" px")
                            }
                        }.padding(3).background(.primary.opacity(0.045),in:Capsule())
                    }
                    Spacer(minLength:8)
                    photoStack.padding(.trailing,4)

                }
                .padding(.horizontal,16).padding(.top,16)
                HStack {
                    VStack(alignment:.leading,spacing:5) {
                        Text("Compression").font(.system(size:18,weight:.semibold))
                        Text("\(model.workspace.queue.count) photos · \(model.finished) completed").font(.caption).foregroundStyle(.secondary)
                    };Spacer()
                }.padding(.horizontal,16).padding(.top,10)
                if model.workspace.queue.isEmpty {
                    Button(action:model.chooseFiles) {
                        VStack(spacing:10) { Image(systemName:"photo.badge.plus").font(.system(size:30,weight:.ultraLight));Text(hovering ? "Drop photos here":"Add photos to get started").font(.callout) }.foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:160)
                    }.buttonStyle(.plain)
                } else {
                    VStack(spacing:8) {
                        HStack {
                            Text(activeRows.first?.message ?? "Prepared file sizes").lineLimit(1)
                            Spacer()
                            if let row=activeRows.first {Text("\(Int(min(1,max(0,row.progress))*100))%").monospacedDigit()}
                        }.font(.caption).foregroundStyle(.secondary)
                        CompressionGraph(pairs:model.workspace.queue.compactMap { model.fileSizes[$0.id].map { CompressionSizePair(original:Double($0.original),exported:Double($0.exported)) } }).frame(maxHeight:.infinity)
                    }.padding(.top,12).frame(height:160)
                }
                Divider().opacity(0.2).padding(.horizontal,16)
                HStack {
                    VStack(alignment:.leading,spacing:6) {Text("Original size").font(.caption).foregroundStyle(.secondary);Text(originalBytes > 0 ? bytes(originalBytes):"—").font(.system(size:24,weight:.medium)).monospacedDigit()}
                    Spacer();Image(systemName:"arrow.right").font(.title2).foregroundStyle(.tertiary);Spacer()
                    VStack(alignment:.leading,spacing:6) {Text("Export size").font(.caption).foregroundStyle(.secondary);
                        Text(originalBytes > 0 ? String(format:"%+.1f%%",(Double(exportBytes)/Double(originalBytes)-1)*100):"—").font(.caption.monospacedDigit()).foregroundStyle(.secondary);Text(originalBytes > 0 ? bytes(exportBytes):"—").font(.system(size:24,weight:.medium)).monospacedDigit()}
                }
                .padding(.horizontal,16).padding(.vertical,16)
            }.background(milk.opacity(reduceTransparency ? 1:0.30),in:RoundedRectangle(cornerRadius:28)).overlay(RoundedRectangle(cornerRadius:28).stroke(edge,lineWidth:1)).shadow(color:.black.opacity(0.025),radius:18,y:12)
            Spacer(minLength:12)
            HStack {
                nav("house",L("Home")) { showExport=false };Spacer()
                nav("slider.horizontal.2.square",L("Export")) { showExport=true };Spacer()
                nav("photo.stack","Photos") {processingOnly=false;showQueue=true}
                Spacer()
                Button(action:model.exportPending) {
                    Text(L("Export")).font(.system(size:19,weight:.medium)).frame(width:128,height:64)
                        .background(LinearGradient(colors:[milk,milk.opacity(0.4)],startPoint:.topLeading,endPoint:.bottomTrailing),in:Capsule())
                        .overlay(Capsule().stroke(edge)).shadow(color:.black.opacity(0.08),radius:14,y:6)
                }.buttonStyle(.plain).disabled(model.waiting == 0 || model.invalidDraft).accessibilityLabel("Export photos")
            }.padding(.horizontal,0)
            if let error=model.error { Button {showQueue=true} label: {Label(L("View error details"),systemImage:"exclamationmark.circle").font(.caption)}.buttonStyle(.plain).foregroundStyle(.red).help(error).padding(.top,8) }
        }.padding(18).foregroundStyle(ink)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
            .background(windowSurface)
            .task(id:model.workspace.queue.count) {if let row=model.workspace.queue.last {model.loadThumbnail(row)}}
            .task(id:model.finished) {await model.refreshFileSizes()}
            .overlay {if hovering {RoundedRectangle(cornerRadius:28).stroke(Color.purple.opacity(0.4),lineWidth:2).padding(20).overlay(Text("Drop photos here").padding(12).background(.regularMaterial,in:Capsule())).allowsHitTesting(false)}}
    }
    @ViewBuilder private var closeControl:some View {
        if #available(macOS 26.0, *) {
            NativeWindowControls().frame(width:38,height:38).glassEffect(.regular,in:Circle())
        } else {
            NativeWindowControls().frame(width:38,height:38).background(.ultraThinMaterial,in:Circle()).overlay(Circle().stroke(edge,lineWidth:0.8))
        }
    }
    private var windowSurface:some View {
        ZStack {
            if reduceTransparency {milk}
            else {RoundedRectangle(cornerRadius:30).fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius:30).fill(scheme == .dark ? Color.black.opacity(0.32):Color.white.opacity(0.16)))}
            RoundedRectangle(cornerRadius:30).fill(LinearGradient(colors:[.white.opacity(0.12),.white.opacity(0.02)],startPoint:.top,endPoint:.bottom))
            RoundedRectangle(cornerRadius:30).strokeBorder(LinearGradient(colors:[.white.opacity(0.35),.white.opacity(0.05)],startPoint:.top,endPoint:.bottom),lineWidth:0.8)
        }.clipShape(RoundedRectangle(cornerRadius:30))
    }
    private var activeRows:[QueueEntry] {model.workspace.queue.filter {$0.status == .processing}}
    private var photoStack:some View {
        Button {processingOnly=false;showQueue=true} label: {
            ZStack {
                Circle().fill(milk.opacity(0.25))
                if let row=activeRows.first,let image=model.thumbnails[row.id] {
                    Image(nsImage:image).resizable().scaledToFill().id(row.id)
                } else {
                    Image(systemName:"photo").font(.system(size:22,weight:.light)).foregroundStyle(.secondary)
                }
            }.frame(width:50,height:50).clipShape(Circle()).overlay(Circle().stroke(edge,lineWidth:1))
        }.buttonStyle(.plain).accessibilityLabel("Currently processing photos")
            .task(id:activeRows.first?.id) {if let row=activeRows.first {model.loadThumbnail(row)}}
            .animation(reduceMotion ? nil:.easeInOut(duration:0.2),value:activeRows.first?.id)
    }
    private var queueView:some View {
        VStack(spacing:16) {
            HStack {Text(processingOnly ? "Processing · \(model.workspace.queue.filter { [.submitted,.processing].contains($0.status) }.count)":"Photos · \(model.workspace.queue.count)").font(.title2.weight(.semibold));Spacer();Button("Done") {showQueue=false}}
            ScrollView {LazyVStack(alignment:.leading,spacing:12) {if let error=model.error {Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)};ForEach(model.workspace.queue.filter { !processingOnly || [.submitted,.processing].contains($0.status) }) {row in QueueRow(row:row)}
                if processingOnly && !model.workspace.queue.contains(where:{[.submitted,.processing].contains($0.status)}) {Text("No photos processing").foregroundStyle(.secondary).padding(.vertical,20)}}}
            HStack {Button(L("Add photos"),action:model.chooseFiles);Spacer();Button(L("Export"),action:model.exportPending).disabled(model.waiting == 0 || model.invalidDraft)}
        }.padding(20).padding(.top,58).background(windowSurface)
    }
    private var compactExport:some View {
        VStack(spacing:12) {
            HStack {Text(L("Export")).font(.title2.weight(.semibold));Spacer();Button("Done") {showExport=false}.keyboardShortcut(.cancelAction)}
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    SettingsControls(pro:model.workspace.mode == .pro)
                    if let error=model.error {Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)}
                }.padding(4)
            }
            HStack {
                Button(action:model.chooseDestination) {Label(model.workspace.destination?.lastPathComponent ?? "Choose folder",systemImage:"folder")}.lineLimit(1)
                Spacer()
                if model.isBusy {Button(L("Cancel"),action:model.cancelAll)}
                Button(L("Export"),action:model.exportPending).disabled(model.waiting == 0 || model.invalidDraft)
            }
        }.padding(20).padding(.top,58).background(windowSurface)
    }
    private func nav(_ symbol:String,_ title:String,action:@escaping ()->Void)->some View {
        Button(action:action) {VStack(spacing:8) {Image(systemName:symbol).font(.system(size:25,weight:.light));Text(title).font(.caption)}}.buttonStyle(.plain).foregroundStyle(title == L("Home") ? ink:Color.secondary).frame(width:60)
    }
    private var detailed: some View {
        VStack(spacing:0) {
            HStack(alignment:.firstTextBaseline) {
                Text("post.").font(.system(size:36,weight:.bold,design:.rounded)).tracking(-2)
                Text("Фотографии, готовые к публикации").font(.system(size:12)).foregroundStyle(.secondary)
                Spacer()
                Button("Done") {showExport=false}.keyboardShortcut(.cancelAction)
                HStack(spacing:6){Circle().fill(model.isBusy ? Color.accent : .green).frame(width:6,height:6);Text(model.isBusy ? "Обработка" : "Всё локально").font(.caption).foregroundStyle(.secondary)}
                Text(model.workspace.mode.rawValue.uppercased()).font(.system(size:10,weight:.semibold,design:.monospaced)).padding(.horizontal,9).padding(.vertical,5).background(Color.primary.opacity(0.05),in:Capsule())
            }.padding(.horizontal,28).padding(.top,20).padding(.bottom,18)
            Divider()
            HSplitView {
                ScrollView {
                    VStack(alignment:.leading,spacing:22) {
                        DropArea(hovering:hovering,compact:true,action:model.chooseFiles)
                        SettingsControls(pro:model.workspace.mode == .pro)
                    }.padding(20)
                }.frame(minWidth:250,idealWidth:270,maxWidth:310)
                VStack(spacing:0) {
                    HStack {
                        Text("Фотографии").font(.headline)
                        Text("\(model.workspace.queue.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        Button(action:model.chooseFiles){Image(systemName:"plus")}.buttonStyle(.borderless).help("Добавить фотографии (⌘O)")
                        Menu {Button(L("Clear completed"),action:model.clearFinished);Button("Применить текущие настройки к ожидающим",action:model.reapply)}label:{Image(systemName:"ellipsis")}.menuStyle(.borderlessButton).fixedSize()
                    }.padding(18)
                    Divider()
                    if model.workspace.queue.isEmpty {emptyQueue}
                    else {
                        List(selection:Binding(get:{model.workspace.selection},set:{model.workspace.selection=$0})) {
                            ForEach(model.workspace.queue) {row in QueueRow(row:row).tag(row.id)}
                        }.listStyle(.inset).scrollContentBackground(.hidden)
                    }
                    if model.workspace.mode == .pro,let row=model.workspace.queue.first(where:{$0.id==model.workspace.selection}) {
                        Divider();ComparisonView(row:row).frame(minHeight:240,idealHeight:320,maxHeight:420)
                    }
                }.frame(minWidth:400)
            }
            Divider()
            if let error=model.error {
                HStack(alignment:.top){Image(systemName:"exclamationmark.circle").foregroundStyle(Color.accent);Text(error).font(.caption).textSelection(.enabled);Spacer();Button("Настройки"){openSettings()};Button{model.error=nil}label:{Image(systemName:"xmark")}.buttonStyle(.plain)}.padding(12).background(Color.accent.opacity(0.06))
                Divider()
            }
            HStack(spacing:16) {
                Button(action:model.chooseDestination){Label(model.workspace.destination?.lastPathComponent ?? "Выбрать папку",systemImage:"folder")}.buttonStyle(.plain).lineLimit(1).help(model.workspace.destination?.path ?? "Укажите папку экспорта")
                Spacer()
                if model.isBusy {Button("Отменить",action:model.cancelAll).buttonStyle(.borderless)}
                Text("Готово: \(model.finished)").font(.caption).foregroundStyle(.secondary)
                Button(action:model.exportPending){Label("Экспортировать\(model.waiting>0 ? " · \(model.waiting)" : "")",systemImage:"arrow.up.right")}.buttonStyle(.borderedProminent).controlSize(.large).disabled(model.waiting==0 || model.invalidDraft)
            }.padding(.horizontal,22).padding(.vertical,16)
        }
    }
    private var emptyQueue: some View {
        VStack(spacing:12) {
            Spacer();Image(systemName:"photo.stack").font(.system(size:38,weight:.ultraLight)).foregroundStyle(.tertiary)
            Text("Здесь будут ваши фотографии").font(.headline)
            Text("Перетащите файлы в окно или нажмите ⌘O.\nОригиналы останутся без изменений.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            HStack(spacing:18){Label("Float32",systemImage:"circle.lefthalf.filled");Label("sRGB",systemImage:"circle.hexagongrid");Text("JPEG 4:4:4")}.font(.system(size:10,design:.monospaced)).foregroundStyle(.tertiary).padding(.bottom,24)
        }.frame(maxWidth:.infinity)
    }
    private func receive(_ providers:[NSItemProvider])->Bool {
        let group=DispatchGroup(),collector=DropCollector()
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter();provider.loadItem(forTypeIdentifier:UTType.fileURL.identifier,options:nil){item,_ in
                defer{group.leave()}
                if let data=item as? Data,let url=URL(dataRepresentation:data,relativeTo:nil){collector.append(url)}
                else if let url=item as? URL{collector.append(url)}
            }
        }
        group.notify(queue:.main){model.add(collector.values)};return true
    }
}
final class DropCollector: @unchecked Sendable {
    private let lock=NSLock();private var urls:[URL]=[]
    func append(_ url:URL){lock.lock();urls.append(url);lock.unlock()}
    var values:[URL]{lock.lock();defer{lock.unlock()};return urls}
}
struct DropArea: View {
    var hovering:Bool;var compact:Bool;var action:()->Void
    var body:some View {
        Button(action:action) {
            VStack(spacing:compact ? 12:20) {
                Image(systemName:"arrow.down.to.line").font(.system(size:compact ? 24:38,weight:.light)).foregroundStyle(hovering ? Color.accent : .secondary)
                VStack(spacing:6){Text("Перетащите фотографии").font(.system(size:compact ? 14:22,weight:.medium));Text(compact ? "или выберите файлы · ⌘O" : "или нажмите, чтобы выбрать").font(.system(size:compact ? 11:13)).foregroundStyle(.secondary)}
            }.frame(maxWidth:.infinity).frame(height:compact ? 142:220)
            .background(hovering ? Color.accent.opacity(0.06) : Color.primary.opacity(0.025),in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(hovering ? Color.accent : Color.primary.opacity(0.16),style:StrokeStyle(lineWidth:1,dash:[5,5])))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Добавить фотографии").help("JPEG, TIFF, PNG, SDR HEIC · до 32 Мп")
    }
}
struct QueueRow:View {
    @EnvironmentObject var model:AppModel
    let row:QueueEntry
    var body:some View {
        HStack(spacing:12) {
            Group {if let image=model.thumbnails[row.id]{Image(nsImage:image).resizable().scaledToFill()}else{Image(systemName:"photo").foregroundStyle(.tertiary)}}.frame(width:46,height:54).background(Color.primary.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius:5))
            VStack(alignment:.leading,spacing:5){Text(row.source.lastPathComponent).font(.system(size:12,weight:.medium)).lineLimit(1).truncationMode(.middle).help(row.source.lastPathComponent);Text(row.status == .processing ? "Processing" : row.message).font(.system(size:10)).foregroundStyle(row.status == .failed ? Color.accent:.secondary).lineLimit(2);if row.status == .processing{ProgressView(value:row.progress).controlSize(.mini)}}
            Spacer(minLength:4)
            if let result=row.result {Button{model.reveal(result.output)}label:{Image(systemName:"arrow.up.forward.square").frame(width:28,height:28)}.buttonStyle(.borderless).accessibilityLabel("Show compressed photo in Finder").help("Показать JPEG в Finder")}
            else if [.failed,.cancelled].contains(row.status){Button{model.retry(row.id)}label:{Image(systemName:"arrow.clockwise").frame(width:28,height:28)}.buttonStyle(.borderless).accessibilityLabel("Retry photo").help("Повторить с прежним снимком настроек")}
            else {Button{model.cancel(row.id)}label:{Image(systemName:"xmark").frame(width:28,height:28)}.buttonStyle(.borderless).accessibilityLabel("Cancel photo").help("Отменить")}
        }.padding(.vertical,7).onAppear{model.loadThumbnail(row)}
        .contextMenu{if let result=row.result {Button("Показать в Finder"){model.reveal(result.output)};Button("Сохранить манифест…"){model.saveManifest(row)}};Button("Показать исходник"){model.reveal(row.source)}}
    }
}

private struct CompressionSizePair {
    let original:Double
    let exported:Double
}
private struct CompressionGraph: View {
    let pairs:[CompressionSizePair]
    @State private var selected:Int?
    private let colors:[Color] = [.init(red:1,green:0.58,blue:0.46),.pink,.purple,.blue]
    // Horizontal endpoint tangents keep every segment within its measured endpoint values.
    private func appendCurve(_ path:inout Path,_ points:[CGPoint]) {
        for i in 1..<max(1,points.count) {
            let a=points[i-1],b=points[i],dx=(b.x-a.x)/3
            path.addCurve(to:b,control1:CGPoint(x:a.x+dx,y:a.y),control2:CGPoint(x:b.x-dx,y:b.y))
        }
    }
    var body:some View {
        GeometryReader { geo in
            let data=pairs.flatMap {[$0.original,$0.exported]}
            let maximum=max(data.max() ?? 1,1)
            let points=data.enumerated().map { i,value in CGPoint(x:data.count == 1 ? geo.size.width/2:CGFloat(i)*geo.size.width/CGFloat(data.count-1),y:35+(1-value/maximum)*max(20,geo.size.height-85)) }
            ZStack {
                if points.isEmpty { Text("Export photos to see file sizes").font(.caption).foregroundStyle(.secondary) }
                Path { path in
                    guard let first=points.first else{return};path.move(to:first)
                    appendCurve(&path,points)
                    if let last=points.last {path.addLine(to:CGPoint(x:last.x,y:geo.size.height-24));path.addLine(to:CGPoint(x:first.x,y:geo.size.height-24));path.closeSubpath()}
                }.fill(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing)).mask(LinearGradient(colors:[.black.opacity(0.45),.clear],startPoint:.top,endPoint:.bottom))
                Path {path in guard let first=points.first else{return};path.move(to:first);appendCurve(&path,points)}.stroke(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing),lineWidth:2)
                ForEach(Array(points.enumerated()),id: \.offset) { i,point in
                    if i % 2 == 1 && (pairs.count <= 12 || selected == i || selected == i-1) {Text(String(format:"%02d",i/2+1)).font(.caption).foregroundStyle(.secondary).padding(5).background(selected == i ? Color.panel:Color.clear,in:Capsule()).position(x:min(max(point.x,14),geo.size.width-14),y:geo.size.height-10)}
                }
                if let i=selected,points.indices.contains(i) {
                    let point=points[i]
                    Path {p in p.move(to:point);p.addLine(to:CGPoint(x:point.x,y:geo.size.height-28))}.stroke(.primary.opacity(0.5),lineWidth:1)
                    Circle().fill(.pink).overlay(Circle().stroke(.white,lineWidth:2)).frame(width:9,height:9).position(point)
                    Text((i % 2 == 0 ? "Original · ":"JPEG · ")+ByteCountFormatter.string(fromByteCount:Int64(data[i]),countStyle:.file)).font(.caption).padding(7).background(.black,in:Capsule()).foregroundStyle(.white).position(x:min(max(point.x,70),geo.size.width-70),y:max(15,point.y-23))
                }
            }.frame(width:geo.size.width,height:geo.size.height).contentShape(Rectangle()).onContinuousHover {phase in switch phase {case .active(let location):selected=points.indices.min(by:{abs(points[$0].x-location.x)<abs(points[$1].x-location.x)});case .ended:selected=nil}}
        }
    }
}
