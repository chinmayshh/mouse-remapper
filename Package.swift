// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MouseRemapper",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MouseRemapper", targets: ["MouseRemapper"])
    ],
    targets: [
        .executableTarget(
            name: "MouseRemapper",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices")
            ]
        )
    ]
)
