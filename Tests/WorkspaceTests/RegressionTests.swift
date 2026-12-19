import Foundation
import Testing
import PostEngine
import PostWorkspace

private func withCompletedPhoto(_ check: (inout Workspace, URL, URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("Кадр 1.tiff")
    let result = folder.appendingPathComponent("Кадр 1-post.jpg")
    try Data([1,2]).write(to: source)
    try Data([3]).write(to: result)
    var w = Workspace()
    w.destination = folder
    let ids = w.add([source])
    try w.submit(ids)
    w.recordCompletion(source: source, output: result)
    w.queue[0].status = .completed
    try check(&w, source, result)
}

@Test func editedOriginalAllowedWhileOldResultVisible() throws {
    try withCompletedPhoto { w, src, output in
        #expect(w.add([src, output]).isEmpty)
        try Data([4,5,6]).write(to: src, options: .atomic)
        #expect(w.add([src, src]).count == 1)
        #expect(w.queue.first?.status == .completed)
        #expect(try Data(contentsOf: output) == Data([3]))
    }
}

@Test func deletedExportAllowsSameOriginalAgain() throws {
    try withCompletedPhoto { w, src, output in
        try FileManager.default.removeItem(at: output)
        #expect(w.add([src]).count == 1)
        #expect(w.add([src]).isEmpty)
    }
}

@Test func editedSameSizeFileRecognizedByModificationTime() throws {
    try withCompletedPhoto { w, src, _ in
        try Data([6,7]).write(to: src)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: src.path)
        #expect(w.add([src]).count == 1)
    }
}

@Test func retryCannotDuplicateAnExistingJob() throws {
    for status in [QueueStatus.pending, .submitted, .processing] {
        for oldStatus in [QueueStatus.failed, .cancelled] {
            var w = Workspace()
            w.exportBesideSources = true
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let original = w.add([url])
            try w.submit(original)
            w.queue[0].status = oldStatus
            let fresh = w.add([url])
            if status != .pending { try w.submit(fresh) }
            w.queue[1].status = status
            w.retry(original[0])
            #expect(w.queue[0].status == oldStatus)
            #expect(w.queue[1].status == status)
        }
    }
}

@Test func customPresetClearsSelectionAndRetainsValues() throws {
    var w = Workspace()
    var s = ProcessingSettings()
    s.quality = 87
    try w.commit(s)
    w.savePreset(name: "Portrait")
    try w.applyPreset(nil)
    #expect(w.defaults.selectedPreset == nil)
    #expect(w.defaults.settings == s)
    #expect(w.defaults.presets.count == 1)
    let data = try JSONEncoder().encode(w.defaults)
    var restored = Workspace()
    try restored.load(JSONDecoder().decode(DefaultsArchive.self, from: data))
    #expect(restored.defaults.selectedPreset == nil)
}

@Test func invalidPresetSelectionRejectedAtomically() throws {
    var w = Workspace()
    w.savePreset(name: "Valid")
    let before = w.defaults
    var bad = before
    bad.selectedPreset = UUID()
    #expect(throws: PostError.self) { try w.load(bad) }
    #expect(w.defaults == before)
    #expect(throws: PostError.self) { try w.applyPreset(UUID()) }
    #expect(w.defaults == before)
}

@Test func duplicatePresetIDsAndStaleValuesAreRejected() throws {
    var w = Workspace()
    w.savePreset(name: "A")
    var bad = w.defaults
    bad.presets.append(bad.presets[0])
    #expect(throws: PostError.self) { try bad.validate() }
    bad = w.defaults
    bad.settings.width = 1440
    #expect(throws: PostError.self) { try bad.validate() }
}

@Test func everyModeUsesSettingsAtExportTime() throws {
    for mode in PresentationMode.allCases {
        var w = Workspace()
        w.mode = mode
        w.exportBesideSources = true
        let ids = w.add([URL(fileURLWithPath: "/tmp/post-test-queue.tiff")])
        var updated = ProcessingSettings()
        updated.width = 1440
        updated.quality = 88
        try w.commit(updated)
        try w.submit(ids)
        try w.commit(ProcessingSettings())
        #expect(w.queue[0].request?.settings == updated)
    }
}

@Test func stalePresetIsRecoveredAsCustomWithoutLosingValidPresets() throws {
    var w = Workspace()
    w.savePreset(name: "Studio")
    var archive = w.defaults
    archive.selectedPreset = UUID()
    archive.settings.width = 3072
    archive.settings.quality = 91
    let bytes = try JSONEncoder().encode(archive)
    let decoded = try JSONDecoder().decode(DefaultsArchive.self, from: bytes)
    var fresh = Workspace()
    try fresh.load(decoded.restoringSelection())
    #expect(fresh.defaults.selectedPreset == nil)
    #expect(fresh.defaults.settings == archive.settings)
    #expect(fresh.defaults.presets == archive.presets)
    try fresh.applyPreset(archive.presets[0].id)
    #expect(fresh.defaults.settings == w.defaults.settings)
    archive.settings.width = 0
    #expect(throws: PostError.self) { try archive.restoringSelection() }
}

@Test func reapplyDoesNotResurrectConflictingFailures() throws {
    var w = Workspace()
    w.exportBesideSources = true
    let src = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    for state in [QueueStatus.failed, .cancelled, .processing] {
        let ids = w.add([src])
        try w.submit(ids)
        w.queue[w.queue.count - 1].status = state
    }
    try w.reapplyToWaiting()
    #expect(w.queue.map { $0.status } == [.failed, .cancelled, .processing])
    w.queue[2].status = .failed
    try w.reapplyToWaiting()
    #expect(w.queue.filter { $0.status == .pending }.count == 1)
}

@Test func noRetryOfOlderFailureAfterSuccessfulReplacement() throws {
    try withCompletedPhoto { w, src, output in
        var old = QueueEntry(source: src)
        old.status = .failed
        w.queue.append(old)
        w.retry(old.id)
        #expect(w.queue.last?.status == .failed)
        try FileManager.default.removeItem(at: output)
        w.retry(old.id)
        #expect(w.queue.last?.status == .pending)
    }
}
