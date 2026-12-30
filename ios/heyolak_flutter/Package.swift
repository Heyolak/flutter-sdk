// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "heyolak_flutter",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "heyolak-flutter", targets: ["heyolak_flutter"]),
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
    ],
    targets: [
        .target(name: "Heyolak", resources: [.copy("Resources/PrivacyInfo.xcprivacy")]),
        .target(
            name: "heyolak_flutter",
            dependencies: ["Heyolak", .product(name: "FlutterFramework", package: "FlutterFramework")]
        ),
    ]
)
