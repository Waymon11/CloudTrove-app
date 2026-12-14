// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CryptoCheck",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/dugleelabs/swift-argon2", from: "1.0.0")
    ],
    targets: [
        .executableTarget(
            name: "CryptoCheck",
            dependencies: [.product(name: "Argon2", package: "swift-argon2")]
        )
    ]
)
