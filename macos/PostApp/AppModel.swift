import SwiftUI
import AppKit
import ImageIO
import PostEngine
import PostWorkspace

@MainActor final class AppModel: ObservableObject {
    @Published var workspace = Workspace()
    @Published var compactPresentation=true
    @Published var error: String?
    @Published var events: [String] = []
    @Published var thumbnails: [UUID:NSImage] = [:]
    @Published var isBusy = false
    @Published var feedback: String?
    @Published var importWarning: String?
    @Published var fileSizes: [UUID: (original: Int64, exported: Int64)] = [:]
    func refreshFileSizes() async {
        let rows=workspace.queue
        let sizes=await Task.detached(priority:.utility) {
            var sizes:[UUID:(original:Int64,exported:Int64)]=[:]
            for row in rows {
                guard let output=row.result?.output,
                      let original=try? row.source.resourceValues(forKeys:[.fileSizeKey]).fileSize,
                      let exported=try? output.resourceValues(forKeys:[.fileSizeKey]).fileSize else {continue}
                sizes[row.id]=(Int64(original),Int64(exported))
            };return sizes
        }.value
        guard !Task.isCancelled else{return}
        let currentIDs=Set(workspace.queue.map(\.id))
        fileSizes=sizes.filter {currentIDs.contains($0.key)}
    }
    @Published var seedDraft: String?
    var invalidDraft: Bool { seedDraft != nil && UInt64(seedDraft!) == nil }
    func updateSeed(_ text: String) { seedDraft=text;if let value=UInt64(text) {var s=settings;s.seed=value;commit(s)} }
    var hasActiveWorker:Bool {worker != nil}
    func prepareForTermination() async {
        let running=worker
        cancelAll()
        await running?.value
    }
    private var worker: Task<Void,Never>?
    private var activeToken: CancellationToken?
    private let settingsURL: URL
    private let modeURL: URL
    private let destinationURL: URL
    private var scopedDestination: URL?
    private var thumbnailOrder: [UUID] = []
    private var thumbnailTasks = Set<UUID>()
    private var persistenceReady = true
    init() {
        let folder=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("post.",isDirectory:true)
        settingsURL=folder.appendingPathComponent("defaults-v1.json");modeURL=folder.appendingPathComponent("presentation.json");destinationURL=folder.appendingPathComponent("destination.bookmark")
        workspace.processedFiles=UserDefaults.standard.dictionary(forKey:"processedFiles-v1") as? [String:String] ?? [:]
        workspace.exportBesideSources=UserDefaults.standard.object(forKey:"exportBesideSources") as? Bool ?? true
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            if FileManager.default.fileExists(atPath: settingsURL.path) {
                let stored = try JSONDecoder().decode(DefaultsArchive.self, from: Data(contentsOf: settingsURL))
                let restored = try stored.restoringSelection()
                try workspace.load(restored)
                if stored.selectedPreset != restored.selectedPreset {
                    events.append(L("Preset unavailable. Restored custom settings."))
                }
            }
            if let d=try? Data(contentsOf:modeURL),let mode=try? JSONDecoder().decode(PostWorkspace.PresentationMode.self,from:d) { workspace.mode=mode }
            if !workspace.exportBesideSources,let bookmark=try? Data(contentsOf:destinationURL) {
                var stale=false
                let url=try URL(resolvingBookmarkData:bookmark,options:[.withSecurityScope],relativeTo:nil,bookmarkDataIsStale:&stale)
                _=url.startAccessingSecurityScopedResource();scopedDestination=url;workspace.destination=url
                if stale { try saveDestination(url) }
            }
        } catch { self.error=L("Could not restore settings/access:")+" \(error.localizedDescription)";events.append(self.error!);persistenceReady=false }
    }
    var settings: ProcessingSettings { workspace.defaults.settings }
    var waiting: Int { workspace.queue.filter { $0.status == .pending }.count }
    var finished: Int { workspace.queue.filter { $0.status == .completed }.count }
    var presetName: String { workspace.defaults.presets.first(where:{$0.id==workspace.defaults.selectedPreset})?.name ?? L("Custom settings") }
    func report(_ text: String) { error=text;events.insert(text,at:0);if events.count>500 {events.removeLast()} }
    func binding<T>(_ path: WritableKeyPath<ProcessingSettings,T>) -> Binding<T> {
        Binding(get:{ self.settings[keyPath:path] },set:{ value in var next=self.settings;next[keyPath:path]=value;self.commit(next) })
    }
    func commit(_ settings: ProcessingSettings) {
        do { var w=workspace;try w.commit(settings);try persist(w.defaults);workspace=w;error=nil;persistenceReady=true } catch { report(error.localizedDescription) }
    }
    private func persist(_ archive: DefaultsArchive) throws { let e=JSONEncoder();e.outputFormatting=[.sortedKeys,.prettyPrinted];try e.encode(archive).write(to:settingsURL,options:.atomic) }
    func changeMode(_ mode: PostWorkspace.PresentationMode) {
        do {try JSONEncoder().encode(mode).write(to:modeURL,options:.atomic);workspace.mode=mode} catch {report(error.localizedDescription)}
    }
    func savePreset(_ name: String) {
        guard !name.trimmingCharacters(in:.whitespaces).isEmpty else{return}
        do {var w=workspace;w.savePreset(name:name);try persist(w.defaults);workspace=w} catch {report(error.localizedDescription)}
    }
    func applyPreset(_ id: UUID?) {
        do {var w=workspace;try w.applyPreset(id);try persist(w.defaults);workspace=w} catch {report(error.localizedDescription)}
    }
    func chooseFiles() {
        let p=NSOpenPanel();p.canChooseDirectories=false;p.allowsMultipleSelection=true
        p.allowedContentTypes=[.jpeg,.tiff,.png,.heic];p.message=L("Choose SDR photos. Originals remain unchanged.")
        if p.runModal() == .OK { add(p.urls) }
    }
    func chooseDestination() {
        let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false;p.canCreateDirectories=true;p.prompt=L("Choose");p.message=L("Folder for prepared JPEGs")
        if p.runModal() == .OK,let url=p.url {
            do {try saveDestination(url);scopedDestination?.stopAccessingSecurityScopedResource();_=url.startAccessingSecurityScopedResource();scopedDestination=url;workspace.destination=url;workspace.exportBesideSources=false;UserDefaults.standard.set(false,forKey:"exportBesideSources");error=nil
            } catch {report(error.localizedDescription)}
        }
    }
    func useSourceFolders() {
        workspace.exportBesideSources=true
        UserDefaults.standard.set(true,forKey:"exportBesideSources")
    }
    private func saveDestination(_ url: URL) throws {try url.bookmarkData(options:[.withSecurityScope],includingResourceValuesForKeys:nil,relativeTo:nil).write(to:destinationURL,options:.atomic)}
    func add(_ urls: [URL]) {
        let files=urls.filter { $0.isFileURL }
        guard !files.isEmpty else {return}
        guard workspace.queue.count+files.count<=1000 else {report(L("Add up to 1000 files per session. Clear completed entries."));return}
        let continueBatch=worker != nil
        let ids=workspace.add(files)
        if !workspace.skippedSources.isEmpty {
            let names=workspace.skippedSources.map(\.lastPathComponent).joined(separator:", ")
            importWarning=L("Already processed or queued — skipped:")+" \(names)"
            events.insert(importWarning!,at:0)
        }
        if continueBatch && !ids.isEmpty {submit(ids)}
    }
    func exportPending() { submit(workspace.queue.filter{$0.status == .pending}.map(\.id)) }
    private func submit(_ ids: [UUID]) {
        guard !invalidDraft else {report(L("Fix the seed field in Pro before exporting."));return}
        guard persistenceReady else {report(L("Settings could not be restored. Save valid settings in Basic/Pro before exporting."));return}
        do {try workspace.submit(ids);error=nil;startWorker()} catch {for i in workspace.queue.indices where ids.contains(workspace.queue[i].id) && workspace.queue[i].status == .pending {workspace.queue[i].message=error.localizedDescription};report(error.localizedDescription);feedback=error.localizedDescription}
    }
    func reapply() {do {try workspace.reapplyToWaiting()} catch {report(error.localizedDescription)}}
    func retry(_ id: UUID) {
        guard workspace.retry(id) else {
            if let row = workspace.queue.first(where: { $0.id == id }) {
                importWarning = L("Already processed or queued — skipped:") + " " + row.source.lastPathComponent
                if let importWarning { events.insert(importWarning, at: 0) }
            }
            return
        }
        if workspace.queue.contains(where:{$0.id == id && $0.status == .pending}) {submit([id])}
        else {startWorker()}
    }
    func cancel(_ id: UUID) {
        guard let i=workspace.queue.firstIndex(where:{$0.id==id}) else{return}
        if workspace.queue[i].status == .processing {activeToken?.cancel()}
        else if [.pending,.submitted].contains(workspace.queue[i].status) {workspace.queue[i].status = .cancelled;workspace.queue[i].message=L("Cancelled")}
    }
    func cancelAll() {for row in workspace.queue where [.pending,.submitted,.processing].contains(row.status) {cancel(row.id)}}
    func clearQueue() {
        let ids=Set(workspace.queue.map(\.id))
        let running=worker
        cancelAll()
        Task {
            await running?.value
            workspace.removeEntries(ids)
            thumbnails=thumbnails.filter {!ids.contains($0.key)}
            thumbnailOrder.removeAll {ids.contains($0)}
            fileSizes=fileSizes.filter {!ids.contains($0.key)}
        }
    }
    func clearFinished() {
        workspace.queue.removeAll{[.completed,.cancelled].contains($0.status)}
        let kept=Set(workspace.queue.map(\.id));thumbnails=thumbnails.filter{kept.contains($0.key)};thumbnailOrder.removeAll{!kept.contains($0)}
        if !workspace.queue.contains(where:{$0.id==workspace.selection}) {workspace.selection=workspace.queue.first?.id}
    }
    private func startWorker() {
        guard worker==nil else{return}
        worker=Task {
            isBusy=true
            while let index=workspace.queue.firstIndex(where:{$0.status == .submitted}),let request=workspace.queue[index].request {
                let id=request.id,token=CancellationToken();activeToken=token
                workspace.queue[index].status = .processing
                let result=await Task.detached(priority:.userInitiated) {
                    Result {
                        if request.destination == request.source.deletingLastPathComponent().appendingPathComponent("post.",isDirectory:true) {
                            try SafePublisher.prepareDestination(request.destination)
                        }
                        return try PostEngine.export(request,token:token,progress:{stage,value in
                        Task { @MainActor [weak self = self] in self?.update(id,stage:stage,value:value) }
                    })}
                }.value
                if let i=workspace.queue.firstIndex(where:{$0.id==id}) {
                    switch result {
                    case .success(let output):
                        workspace.recordCompletion(source:request.source,output:output.output)
                        UserDefaults.standard.set(workspace.processedFiles,forKey:"processedFiles-v1")
                        workspace.queue[i].status = .completed;workspace.queue[i].progress=1;workspace.queue[i].result=output
                        workspace.queue[i].message="\(output.manifest.width) × \(output.manifest.height) · \(L("Done"))"
                        let text="\(request.source.lastPathComponent) → \(output.output.lastPathComponent)"
                        events.insert(text,at:0);feedback=text
                        for warning in output.manifest.warnings {events.insert("\(request.source.lastPathComponent): \(warning)",at:0)}
                        await refreshFileSizes()
                    case .failure(let failure):
                        let cancelled=failure is CancellationError
                        workspace.queue[i].status=cancelled ? .cancelled : .failed
                        workspace.queue[i].message=cancelled ? L("Cancelled") : failure.localizedDescription
                        report("\(request.source.lastPathComponent): \(workspace.queue[i].message)")
                    }
                }
            }
            activeToken=nil;isBusy=false;worker=nil
            let previous=feedback
            Task {try? await Task.sleep(for:.seconds(6));if feedback==previous {feedback=nil}}
        }
    }
    private func update(_ id: UUID,stage: String,value: Double) {
        if let i=workspace.queue.firstIndex(where:{$0.id==id}),workspace.queue[i].status == .processing {workspace.queue[i].message=stage;workspace.queue[i].progress=value}
    }
    func loadThumbnail(_ row: QueueEntry) {
        guard thumbnails[row.id]==nil,!thumbnailTasks.contains(row.id),thumbnailTasks.count<4 else{return}
        thumbnailTasks.insert(row.id)
        Task {
            let cg=await Task.detached(priority:.utility) { PreviewLoader.thumbnail(row.source,maximum:180) }.value
            thumbnailTasks.remove(row.id)
            guard workspace.queue.contains(where:{$0.id==row.id}),let cg else{return}
            thumbnails[row.id]=NSImage(cgImage:cg,size:NSSize(width:cg.width,height:cg.height));thumbnailOrder.append(row.id)
            while thumbnailOrder.count>40 {thumbnails.removeValue(forKey:thumbnailOrder.removeFirst())}
        }
    }
    func reveal(_ url: URL) {NSWorkspace.shared.activateFileViewerSelecting([url])}
    func saveManifest(_ row: QueueEntry) {
        guard let manifest=row.result?.manifest else{return}
        let panel=NSSavePanel();panel.nameFieldStringValue="\(row.source.deletingPathExtension().lastPathComponent)-post.json";panel.allowedContentTypes=[.json]
        if panel.runModal() == .OK,let url=panel.url {do {let e=JSONEncoder();e.outputFormatting=[.prettyPrinted,.sortedKeys];try e.encode(manifest).write(to:url,options:.atomic)} catch {report(error.localizedDescription)}}
    }
}
enum PreviewLoader {
    static func thumbnail(_ url: URL,maximum: Int) -> CGImage? {
        autoreleasepool {
            guard (try? PostEngine.inspect(url)) != nil, let src=CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary) else{return nil}
            return CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:maximum,kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
        }
    }
}
