import Testing
@main struct CheckRunner {
    static func main() async { await Testing.__swiftPMEntryPoint() as Never }
}
