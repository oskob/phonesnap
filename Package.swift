// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PhoneSnap", platforms: [.macOS(.v14)], products: [.executable(name: "PhoneSnap", targets: ["PhoneSnap"])], targets: [.executableTarget(name: "PhoneSnap"), .testTarget(name: "PhoneSnapTests", dependencies: ["PhoneSnap"])])
