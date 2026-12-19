import Foundation
import PostEngine
public enum PresentationMode: String, Codable, CaseIterable, Sendable { case simple = "Simple", basic = "Basic", pro = "Pro" }
public enum QueueStatus: String, Codable, Sendable { case pending, submitted, processing, completed, failed, cancelled }
public struct QueueEntry: Identifiable, Sendable {
    public let id: UUID
    public let source: URL
    public var status: QueueStatus = .pending
    public var request: JobRequest?
    public var message = "В очереди"
    public var progress = 0.0
    public var result: ExportResult?
    public init(source: URL) { id=UUID();self.source=source }
}
public struct DefaultsArchive: Codable, Equatable, Sendable {
    public var version=1
    public var settings: ProcessingSettings
    public var presets: [NamedPreset]
    public var selectedPreset: UUID?
    public init(settings: ProcessingSettings = ProcessingSettings(), presets: [NamedPreset] = [], selectedPreset: UUID? = nil) { self.settings=settings;self.presets=presets;self.selectedPreset=selectedPreset }
    public func validate() throws {
        guard version == 1 else { throw PostError.settings("Неизвестная версия файла настроек.") }
        _ = try settings.validated()
        var ids = Set<UUID>()
        for preset in presets {
            guard ids.insert(preset.id).inserted else {
                throw PostError.settings("Повторяется идентификатор пресета.")
            }
            _ = try preset.settings.validated()
        }
        if let selectedPreset, presets.first(where: { $0.id == selectedPreset })?.settings != settings {
            throw PostError.settings("Выбранный пресет отсутствует или не соответствует настройкам.")
        }
    }

    // Preserve valid custom values when only an old selection reference is stale.
    public func restoringSelection() throws -> Self {
        var archive = self
        if let selectedPreset, presets.first(where: { $0.id == selectedPreset })?.settings != settings {
            archive.selectedPreset = nil
        }
        try archive.validate()
        return archive
    }
}
public struct Workspace: Sendable {
    public var mode: PresentationMode = .basic
    public private(set) var defaults = DefaultsArchive()
    public var exportBesideSources=false
    public var destination: URL?
    public var selection: UUID?
    public var queue: [QueueEntry] = []
    public var processedFiles: [String:String] = [:]
    public private(set) var skippedSources: [URL] = []
    public init() {}
    private func identity(_ url: URL) -> String {
        let canonical=url.resolvingSymlinksInPath().standardizedFileURL
        let values=try? canonical.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey])
        return "\(canonical.path)|\(values?.fileSize ?? -1)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? -1)"
    }
    public mutating func recordCompletion(source: URL, output: URL) {
        processedFiles[identity(source)]=output.path
        processedFiles[identity(output)]=output.path
    }
    public var overallProgress: Double {
        guard !queue.isEmpty else {return 0}
        return queue.reduce(0) {sum,row in
            sum + ([.completed,.failed,.cancelled].contains(row.status) ? 1 :
                   row.status == .processing ? min(1,max(0,row.progress)) : 0)
        } / Double(queue.count)
    }
    public mutating func removeEntries(_ ids: Set<UUID>) {
        queue.removeAll {ids.contains($0.id) && $0.status != .processing}
        if !queue.contains(where:{$0.id == selection}) {selection=queue.first?.id}
    }
    public mutating func load(_ archive: DefaultsArchive) throws { try archive.validate();defaults=archive }
    public mutating func commit(_ settings: ProcessingSettings) throws {
        defaults.settings=try settings.validated()
        if let id=defaults.selectedPreset,defaults.presets.first(where:{$0.id==id})?.settings != settings { defaults.selectedPreset=nil }
    }
    public mutating func savePreset(name: String) {
        let p=NamedPreset(name:name,settings:defaults.settings);defaults.presets.append(p);defaults.selectedPreset=p.id
    }
    public mutating func applyPreset(_ id: UUID?) throws {
        guard let id else { defaults.selectedPreset = nil; return }
        guard let p = defaults.presets.first(where: { $0.id == id }) else {
            throw PostError.settings("Пресет не найден.")
        }
        try commit(p.settings);defaults.selectedPreset=p.id
    }
    // Only live jobs reserve a source. Completed rows describe the previous
    // file version, whose identity was recorded when the JPEG was saved.
    private var reservedSources: Set<String> {
        Set(queue.compactMap { row in
            switch row.status {
            case .pending, .submitted, .processing: return identity(row.source)
            case .completed, .cancelled, .failed: return nil
            }
        })
    }

    private func hasExport(_ key: String) -> Bool {
        guard let path = processedFiles[key] else { return false }
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    @discardableResult public mutating func add(_ sources: [URL]) -> [UUID] {
        skippedSources = []
        var known = reservedSources
        var accepted = [UUID]()
        for url in sources {
            let key = identity(url)
            guard known.insert(key).inserted, !hasExport(key) else {
                skippedSources.append(url)
                continue
            }
            let entry = QueueEntry(source: url)
            queue.append(entry)
            accepted.append(entry.id)
        }
        if selection == nil { selection = accepted.first }
        return accepted
    }
    public mutating func submit(_ ids: [UUID]) throws {
        guard exportBesideSources || destination != nil else { throw PostError.io("Выберите папку экспорта в Настройках (⌘,).") }
        let s=try defaults.settings.validated()
        let selected = Set(ids)
        for i in queue.indices where selected.contains(queue[i].id) && queue[i].status == .pending {
            queue[i].request=try JobRequest(id:queue[i].id,source:queue[i].source,destination:exportBesideSources ? queue[i].source.deletingLastPathComponent().appendingPathComponent("post.",isDirectory:true):destination!,settings:s)
            queue[i].status = .submitted;queue[i].message="Ожидает обработки"
        }
    }
    @discardableResult public mutating func retry(_ id: UUID) -> Bool {
        guard let i = queue.firstIndex(where: { $0.id == id }),
              [.failed, .cancelled].contains(queue[i].status) else { return false }
        let key = identity(queue[i].source)
        guard !reservedSources.contains(key), !hasExport(key) else { return false }
        queue[i].status = queue[i].request == nil ? .pending : .submitted
        queue[i].message = "Повторная попытка"
        queue[i].progress = 0
        return true
    }
    public mutating func reapplyToWaiting() throws {
        guard exportBesideSources || destination != nil else { throw PostError.io("Выберите папку экспорта.") }
        var known = reservedSources
        for i in queue.indices where [.pending,.submitted,.failed,.cancelled].contains(queue[i].status) {
            if [.failed, .cancelled].contains(queue[i].status) {
                let key = identity(queue[i].source)
                guard known.insert(key).inserted, !hasExport(key) else { continue }
            }
            queue[i].request=try JobRequest(id:queue[i].id,source:queue[i].source,destination:exportBesideSources ? queue[i].source.deletingLastPathComponent().appendingPathComponent("post.",isDirectory:true):destination!,settings:defaults.settings)
            if queue[i].status == .failed || queue[i].status == .cancelled { queue[i].status = .pending }
        }
    }
}
