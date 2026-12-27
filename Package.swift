// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Keybind",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "keybind", targets: ["Keybind"])],
    dependencies: [.package(url: "https://github.com/dduan/TOMLDecoder.git", exact: "0.4.5")],
    targets: [
        .executableTarget(name: "Keybind", dependencies: ["TOMLDecoder"]),
        .testTarget(name: "KeybindTests", dependencies: ["Keybind"])
    ]
)
