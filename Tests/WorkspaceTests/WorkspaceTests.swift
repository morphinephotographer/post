import Testing
import Foundation
import PostEngine
@testable import PostWorkspace

@Test func modesPreserveAdvancedSettingsSnapshotsAndPresetIdentity() throws {
    var w=Workspace();w.destination=URL(fileURLWithPath:"/tmp/post-test-destination")
    var settings=ProcessingSettings();settings.width=1440;settings.composition = .crop;settings.anchorX=0.23;settings.anchorY=0.82;settings.quality=95;settings.dither=true;settings.seed=29301;settings.domain = .encoded;settings.background=RGBColor(r:0.8,g:0.3,b:0.1)
    try w.commit(settings);w.savePreset(name:"Test custom")
    let preset=w.defaults.selectedPreset,hash=try settings.hash
    let ids=w.add([URL(fileURLWithPath:"/tmp/photo.tiff")]);try w.submit(ids);w.queue[0].status = .processing
    let selection=w.selection,destination=w.destination
    for mode in [PresentationMode.simple,.basic,.pro,.simple] {
        w.mode=mode
        #expect(w.defaults.settings==settings);#expect(w.defaults.selectedPreset==preset);#expect(w.queue.count==1);#expect(w.queue[0].status == .processing);#expect(try w.queue[0].request?.settings.hash==hash);#expect(w.selection==selection);#expect(w.destination==destination)
    }
    var later=settings;later.quality=100;try w.commit(later)
    #expect(w.defaults.selectedPreset==nil);#expect(w.queue[0].request?.settings.quality==95)
    #expect(w.defaults.presets.first?.settings.quality==95)
}
@Test func enteringSimpleNeverSubmitsOldQueue() throws {
    var w=Workspace();w.destination=URL(fileURLWithPath:"/tmp");let old=w.add([URL(fileURLWithPath:"/tmp/a.jpg")]);w.mode = .simple
    #expect(w.queue[0].status == .pending);#expect(w.queue[0].request==nil)
    let new=w.add([URL(fileURLWithPath:"/tmp/b.jpg")]);try w.submit(new)
    #expect(w.queue.first(where:{$0.id==old[0]})?.request==nil)
    #expect(w.queue.first(where:{$0.id==new[0]})?.status == .submitted)
    try w.submit(new);#expect(w.queue.count==2)
}
@Test func archiveRoundTripAndIncompatibleSettings() throws {
    var w=Workspace();var s=ProcessingSettings();s.dither=true;s.seed=199;s.quality=87;try w.commit(s);w.savePreset(name:"Film test")
    let data=try JSONEncoder().encode(w.defaults),archive=try JSONDecoder().decode(DefaultsArchive.self,from:data)
    var restored=Workspace();try restored.load(archive);#expect(restored.defaults==w.defaults)
    var invalid=archive;invalid.version=2;#expect(throws:PostError.self){try restored.load(invalid)};#expect(restored.defaults==w.defaults)
    var bad=s;bad.width=2160;#expect(throws:PostError.self){try restored.commit(bad)};#expect(restored.defaults.settings==s)
}
@Test func missingDestinationLeavesQueueUnsubmitted() throws {
    var w=Workspace();let ids=w.add([URL(fileURLWithPath:"/tmp/a.jpg")]);#expect(throws:PostError.self){try w.submit(ids)};#expect(w.queue[0].request==nil);#expect(w.queue[0].status == .pending)
}
@Test func retryPreservesSnapshotUntilExplicitReapply() throws {
    var w=Workspace();w.destination=URL(fileURLWithPath:"/tmp/one");let ids=w.add([URL(fileURLWithPath:"/tmp/a.jpg")]);try w.submit(ids);w.queue[0].status = .failed
    var s=w.defaults.settings;s.quality=88;try w.commit(s);w.destination=URL(fileURLWithPath:"/tmp/two");w.retry(ids[0]);#expect(w.queue[0].request?.settings.quality==99);#expect(w.queue[0].request?.destination.path=="/tmp/one")
    try w.reapplyToWaiting();#expect(w.queue[0].request?.settings.quality==88);#expect(w.queue[0].request?.destination.path=="/tmp/two")
}
@Test func simplePausedDropKeepsSettingsUntilDestinationChosen() throws {
    var w=Workspace();w.mode = .simple
    var s=ProcessingSettings();s.quality=92;try w.commit(s)
    let ids=w.add([URL(fileURLWithPath:"/tmp/simple.tiff")]);#expect(throws:PostError.self){try w.submit(ids)}
    var later=s;later.quality=84;try w.commit(later);w.mode = .basic;w.destination=URL(fileURLWithPath:"/tmp/output")
    try w.submit(ids);#expect(w.queue[0].request?.settings.quality==92)
    try w.reapplyToWaiting();#expect(w.queue[0].request?.settings.quality==84)
}

@Test func sourceFolderDestinationsRemainPerPhotoAndSnapshotOnSubmit() throws {
    var w=Workspace();w.exportBesideSources=true
    let ids=w.add([URL(fileURLWithPath:"/tmp/session-a/a.tiff"),URL(fileURLWithPath:"/tmp/session-b/b.png")])
    #expect(w.queue.allSatisfy {$0.status == .pending && $0.request == nil})
    try w.submit(ids)
    #expect(w.queue[0].request?.destination.path == "/tmp/session-a/post.")
    #expect(w.queue[1].request?.destination.path == "/tmp/session-b/post.")
    w.exportBesideSources=false;w.destination=URL(fileURLWithPath:"/tmp/custom")
    #expect(w.queue[0].request?.destination.path == "/tmp/session-a/post.")
    w.queue[0].status = .failed;w.retry(ids[0])
    #expect(w.queue[0].request?.destination.path == "/tmp/session-a/post.")
    let next=w.add([URL(fileURLWithPath:"/tmp/session-c/c.jpg")]);try w.submit(next)
    #expect(w.queue.last?.request?.destination.path == "/tmp/custom")
    w.exportBesideSources=true
    try w.reapplyToWaiting()
    #expect(w.queue.last?.request?.destination.path == "/tmp/session-c/post.")
}

@Test func duplicateImportsSkipProcessedFilesAndContinueWithNewOnes() throws {
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:folder)}
    let source=folder.appendingPathComponent("source.png"),output=folder.appendingPathComponent("ready.jpg")
    try Data([1]).write(to:source);try Data([2]).write(to:output)
    var w=Workspace();w.exportBesideSources=true
    w.recordCompletion(source:source,output:output)
    let history=w.processedFiles
    var restored=Workspace();restored.processedFiles=history
    let fresh=folder.appendingPathComponent("fresh.png")
    let ids=restored.add([source,output,fresh,fresh])
    #expect(ids.count == 1);#expect(restored.skippedSources.count == 3)
    #expect(restored.queue.first?.source == fresh)
    try Data([1,2,3]).write(to:source)
    #expect(restored.add([source]).count == 1)
    try FileManager.default.removeItem(at:output)
    #expect(w.add([source]).count == 1)
}

@Test func activeBatchAcceptsNewSnapshotsAndClearPreservesNewEntries() throws {
    var w=Workspace();w.exportBesideSources=true
    let first=w.add([URL(fileURLWithPath:"/tmp/batch-a.png")]);try w.submit(first)
    w.queue[0].status = .processing;w.queue[0].progress=0.5
    #expect(w.overallProgress == 0.5)
    var settings=w.defaults.settings;settings.quality=88;try w.commit(settings)
    let second=w.add([URL(fileURLWithPath:"/tmp/batch-b.png")]);try w.submit(second)
    #expect(w.queue[0].request?.settings.quality == 99)
    #expect(w.queue[1].request?.settings.quality == 88)
    #expect(w.overallProgress == 0.25)
    w.removeEntries(Set(first))
    #expect(w.queue.count == 2) // Active job must finish cancellation before removal.
    w.queue[0].status = .cancelled
    w.removeEntries(Set(first))
    #expect(w.queue.map(\.id) == second)
    w.queue[0].status = .failed
    #expect(w.overallProgress == 1)
}
