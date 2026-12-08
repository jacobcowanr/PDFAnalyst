// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PDFAnalyst",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "PDFAnalyst", targets: ["PDFAnalyst"])
    ],
    targets: [
        .executableTarget(
            name: "PDFAnalyst",
            path: "Sources/PDFAnalyst"
        )
    ]
)