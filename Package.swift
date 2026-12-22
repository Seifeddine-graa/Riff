// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Riff",
    platforms: [.iOS(.v17)],
    products: [.library(name: "Riff", targets: ["Riff"])],
    targets: [.target(name: "Riff")],
    swiftLanguageModes: [.v5]
)
