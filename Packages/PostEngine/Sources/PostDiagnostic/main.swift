import Foundation
import PostEngine
import CPostJPEG
import Darwin

struct StageSample: Codable, Sendable {
    let label: String
    let progress: Double
    let elapsedSeconds: Double
    let peakFootprintBytes: UInt64
    let currentFootprintBytes: UInt64
}
struct DiagnosticRun: Codable {
    let output: String
    let manifest: JobManifest
    let stages: [StageSample]
}
struct DiagnosticReport: Codable {
    let engine: String
    let os: String
    let physicalMemoryBytes: UInt64
    let benchmarkAdmission: Bool
    let watchdogBytes: UInt64
    let runs: [DiagnosticRun]
}
final class StageRecorder: @unchecked Sendable {
    private let lock=NSLock()
    private var values=[StageSample]()
    private let start=Date()
    func add(_ label:String,_ progress:Double) {
        let sample=StageSample(label:label,progress:progress,elapsedSeconds:Date().timeIntervalSince(start),peakFootprintBytes:post_peak_memory(),currentFootprintBytes:post_current_memory())
        lock.lock();values.append(sample);lock.unlock()
        print("\(Int(progress*100))% \(label) | \(String(format:"%.3f",sample.elapsedSeconds)) s | peak \(sample.peakFootprintBytes) bytes | current \(sample.currentFootprintBytes)");fflush(stdout)
    }
    var samples:[StageSample] { lock.lock();defer{lock.unlock()};return values }
}
let args=CommandLine.arguments
if args.count<3 {print("Usage: post-diagnostic INPUT DESTINATION [1080|1440|3072] [--report FILE] [--repeat N] [--cancel-at FRACTION]");exit(2)}
func option(_ name:String)->String? {guard let i=args.firstIndex(of:name),i+1<args.count else{return nil};return args[i+1]}
let repetitions=Int(option("--repeat") ?? "1") ?? 0
let cancelAt=option("--cancel-at").flatMap(Double.init)
guard (1...100).contains(repetitions) else {fputs("repeat must be 1...100\n",stderr);exit(2)}
#if POST_102MP_BENCHMARK
let experimental=true
#else
let experimental=false
#endif
let watchdogBytes=UInt64(4.75*1024*1024*1024)
let watchdogQueue=DispatchQueue(label:"post.diagnostic.watchdog")
let watchdog=DispatchSource.makeTimerSource(queue:watchdogQueue)
watchdog.schedule(deadline:.now(),repeating:.milliseconds(20))
watchdog.setEventHandler { @Sendable [watchdogBytes] in
    let peak=post_peak_memory()
    if peak>watchdogBytes {fputs("BENCHMARK ABORT: process footprint \(peak) exceeded \(watchdogBytes) bytes.\n",stderr);fflush(stdout);_exit(86)}
}
let pressure=DispatchSource.makeMemoryPressureSource(eventMask:.critical,queue:watchdogQueue)
pressure.setEventHandler { @Sendable in fputs("BENCHMARK ABORT: critical system memory pressure.\n",stderr);fflush(stdout);_exit(87)}
watchdog.resume();pressure.resume()
defer{watchdog.cancel();pressure.cancel()}
do {
    var settings=ProcessingSettings()
    if args.count>3,!args[3].hasPrefix("--") {settings.width=Int(args[3]) ?? 0}
    let request=try JobRequest(source:URL(fileURLWithPath:args[1]),destination:URL(fileURLWithPath:args[2],isDirectory:true),settings:settings)
    var runs=[DiagnosticRun]()
    func writeReport() throws -> Data {
        let report=DiagnosticReport(engine:PostEngine.version,os:ProcessInfo.processInfo.operatingSystemVersionString,physicalMemoryBytes:ProcessInfo.processInfo.physicalMemory,benchmarkAdmission:experimental,watchdogBytes:watchdogBytes,runs:runs)
        let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        let data=try encoder.encode(report)
        if let path=option("--report") {try data.write(to:URL(fileURLWithPath:path),options:.atomic)}
        return data
    }
    for _ in 0..<repetitions {
        let recorder=StageRecorder(),token=CancellationToken()
        let result=try PostEngine.export(request,token:token,progress:{label,p in recorder.add(label,p);if let cancelAt,p>=cancelAt{token.cancel()}})
        runs.append(DiagnosticRun(output:result.output.path,manifest:result.manifest,stages:recorder.samples))
        print(result.output.path)
        _ = try writeReport()
    }
    print(String(decoding:try writeReport(),as:UTF8.self))
} catch {fputs("\(error.localizedDescription)\n",stderr);exit(error is CancellationError ? 3:1)}
