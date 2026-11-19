// swift-tools-version: 6.0
import PackageDescription

// The native engine. Seven modules, one binary, no dependency outside the
// system frameworks — see docs/architecture/overview.md §5.
//
// `EngineMain` is not a module of the design: it exists because a SwiftPM
// executable target cannot be imported by a test target, and everything worth
// testing (argv parsing, the JSONL writer, exit codes) lives in `EngineCLI`.
let package = Package(
    name: "VibeduckEngine",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "vibeduck-engine", targets: ["EngineMain"]),
    ],
    targets: [
        .target(name: "EngineArchive"),
        .target(name: "EngineManifest"),
        .target(name: "EngineJSTokenizer"),
        .target(name: "EngineQuirks"),
        .target(name: "EngineReport"),
        .target(
            name: "EngineCore",
            dependencies: [
                "EngineArchive",
                "EngineManifest",
                "EngineJSTokenizer",
                "EngineQuirks",
                "EngineReport",
            ]
        ),
        .target(name: "EngineCLI", dependencies: ["EngineCore"]),
        .executableTarget(name: "EngineMain", dependencies: ["EngineCLI"]),
        .testTarget(
            name: "EngineCLITests",
            dependencies: [
                "EngineCLI", "EngineCore", "EngineArchive", "EngineManifest",
                "EngineJSTokenizer", "EngineQuirks",
            ]
        ),
    ]
)
