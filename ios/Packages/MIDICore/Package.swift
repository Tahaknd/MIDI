// swift-tools-version:5.9
import PackageDescription

// Platformdan bağımsız çekirdek: ses motoru (DSP), davul sentezi, modeller.
// Linux'ta da derlenir ve test edilir: `swift test`
let package = Package(
    name: "MIDICore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "MIDICore", targets: ["MIDICore"])],
    targets: [
        .target(name: "MIDICore"),
        .testTarget(name: "MIDICoreTests", dependencies: ["MIDICore"]),
    ]
)
