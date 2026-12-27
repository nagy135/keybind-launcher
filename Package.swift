// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "keybind-launcher",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "keybind-launcher", targets: ["KeybindLauncher"])],
    dependencies: [.package(url: "https://github.com/dduan/TOMLDecoder.git", exact: "0.4.5")],
    targets: [
        .executableTarget(name: "KeybindLauncher", dependencies: ["TOMLDecoder"]),
        .testTarget(name: "KeybindLauncherTests", dependencies: ["KeybindLauncher"])
    ]
)
