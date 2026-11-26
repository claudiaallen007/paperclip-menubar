// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PaperclipMenuBar",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "PaperclipMenuBar", targets: ["PaperclipMenuBar"]),
    ],
    targets: [
        .executableTarget(name: "PaperclipMenuBar"),
    ]
)
