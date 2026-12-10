// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Card-iOS",
    platforms: [.iOS(.v15)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "Card-iOS",
            targets: ["Card-iOS"]),
    ], 
    dependencies: [
        // Dependencies declare other packages that this package depends on.
        .package(url: "https://github.com/Tap-Payments/SwiftEntryKit.git", from: "2.0.2"),
        .package(url: "https://github.com/Tap-Payments/SharedDataModels-iOS.git", from: "0.0.1"),
        .package(url: "https://github.com/Tap-Payments/TapCardScannerWebWrapper-iOS.git", exact: "0.0.11"),
        .package(url: "https://github.com/Tap-Payments/TapFontKit-iOS.git", from: "0.0.13") // 0.0.13+ ships the font licences
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "Card-iOS",
            dependencies: ["SwiftEntryKit",
                           "SharedDataModels-iOS",
                           "TapFontKit-iOS",
                           "TapCardScannerWebWrapper-iOS"],
                             resources: [.copy("Resources/Dark_Mode_Button_Loader.json"),
                                         .copy("Resources/Light_Mode_Button_Loader.json"),
                                         .process("Resources/TapCardMedia.xcassets")],
            swiftSettings: [
                    .define("SPM")
                  ]
            ),
        .testTarget(
            name: "Card-iOSTests",
            dependencies: ["Card-iOS"]),
    ],
    swiftLanguageVersions: [.v5]
)
