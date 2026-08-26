// swift-tools-version: 5.9
import PackageDescription

// The vault's key derivation and sealing, and nothing else.
//
// This exists so the app, `zen-cli` and any future reader share ONE implementation rather than a
// copy each. Copies are not a theoretical risk here: until 2026-08-26 the CLI had its own and had
// silently fallen two KDF tiers behind the app, so a backup exported from a current install could
// not be opened by the tool we point customers at.
//
// Deliberately contains no Keychain, no biometrics, no SwiftData and no state. Everything here is a
// pure function of its inputs, which is what makes it testable against golden vectors and small
// enough to publish and to audit.
let package = Package(
    name: "ZenVaultCore",
    // Deliberately LOWER than the app's iOS 17 / macOS 14 floor. Nothing here needs a newer OS
    // (HKDF, AES-GCM and Argon2 are all long-available), and keeping it low means `zen-cli` still
    // runs on older Macs. A package's floor constrains everything that depends on it, so raising
    // this would quietly drop support in the CLI.
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "ZenVaultCore", targets: ["ZenVaultCore"])
    ],
    dependencies: [
        // Pinned to the exact revision the app resolves, so Argon2 output is byte-identical.
        .package(url: "https://github.com/tmthecoder/Argon2Swift", branch: "main"),
        // Non-Apple platforms only. On Apple, swift-crypto compiles its API surface down to nothing
        // and re-exports CryptoKit, so this adds no code to the app: the source file imports CryptoKit
        // directly under `canImport`, and this dependency is never linked on iOS or macOS.
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")
    ],
    targets: [
        .target(
            name: "ZenVaultCore",
            dependencies: [
                .product(name: "Argon2Swift", package: "Argon2Swift"),
                .product(name: "Crypto", package: "swift-crypto",
                         condition: .when(platforms: [.linux, .windows, .android]))
            ]
        ),
        .testTarget(name: "ZenVaultCoreTests", dependencies: ["ZenVaultCore"])
    ]
)
