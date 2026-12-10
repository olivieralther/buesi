// swift-tools-version:5.4
import PackageDescription

let package = Package(
    name: "Buesi",
    platforms: [.macOS(.v11)],
    targets: [
        .executableTarget(
            name: "Buesi",
            path: "Sources/Buesi"
        )
    ]
)
