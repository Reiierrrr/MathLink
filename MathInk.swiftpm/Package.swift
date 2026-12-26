// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "MathInk",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "MathInk",
            targets: ["AppModule"],
            bundleIdentifier: "com.mathink.study02",
            displayVersion: "0.20.1",
            bundleVersion: "34",
            appIcon: .placeholder(icon: .pencil),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [.pad, .phone],
            supportedInterfaceOrientations: [
                .portrait, .landscapeLeft, .landscapeRight,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    targets: [.executableTarget(name: "AppModule", path: "Sources", resources: [.copy("Resources/RowNet.bin"), .copy("Resources/Layout15.bin"), .copy("Resources/Sequence17.bin"), .copy("Resources/Sequence18.bin"), .copy("Resources/Visual17.bin")])]
)
