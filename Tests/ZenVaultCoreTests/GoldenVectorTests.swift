import XCTest
@testable import ZenVaultCore

#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// The contract with the shipping app.
///
/// These fixtures were produced by the app's own crypto, not by this module, so a pass here means
/// this module reproduces what the app actually wrote. That is the only claim worth making: two
/// implementations agreeing with each other is exactly how the CLI drifted two tiers behind without
/// a single test going red.
final class GoldenVectorTests: XCTestCase {

    /// Fixtures live beside the crypto they pin, so this package is self-contained and can be
    /// published, cloned and verified on its own. Every other reader points here.
    private var fixtures: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // ZenVaultCoreTests
            .appendingPathComponent("Fixtures")
    }

    private struct Backup: Decodable {
        let keyEnvelopeSalt: Data?
        let keyEnvelopeWrappedDEK: Data?
        let keyEnvelopeKDFData: Data?
    }

    private struct Expected: Decodable {
        let kdfMarker: Int?
        let masterPassword: String
        let secretKey: String?
    }

    private func load(_ name: String) throws -> (Backup, Expected) {
        let backup = try JSONDecoder().decode(
            Backup.self, from: Data(contentsOf: fixtures.appendingPathComponent("golden-\(name)backup.json")))
        let expected = try JSONDecoder().decode(
            Expected.self, from: Data(contentsOf: fixtures.appendingPathComponent("golden-\(name)expected.json")))
        return (backup, expected)
    }

    /// Every marker the app can write must unwrap here to a usable DEK.
    func testUnwrapsEveryGoldenEnvelope() throws {
        for name in ["", "adaptive-", "secretkey-"] {
            let (backup, expected) = try load(name)
            let salt = try XCTUnwrap(backup.keyEnvelopeSalt)
            let wrapped = try XCTUnwrap(backup.keyEnvelopeWrappedDEK)
            let marker = try XCTUnwrap(backup.keyEnvelopeKDFData?.first)
            if let declared = expected.kdfMarker { XCTAssertEqual(Int(marker), declared, "marker in \(name)") }

            let wrapKey = try ZenVaultKDF.deriveWrapKey(
                marker: marker,
                passwordUTF8: Array(expected.masterPassword.utf8),
                salt: salt,
                secretKeyNormalized: expected.secretKey.map(ZenVaultKDF.normalizeSecretKey)
            )
            let dek = try ZenVaultKDF.openDEK(wrapped, using: wrapKey)
            XCTAssertEqual(dek.bitCount, 256, "DEK should be 256 bits for marker \(marker)")
        }
    }

    /// The Secret Key tier exists so that the correct password is not sufficient.
    func testSecretKeyTierRefusesPasswordAlone() throws {
        let (backup, expected) = try load("secretkey-")
        let salt = try XCTUnwrap(backup.keyEnvelopeSalt)
        let wrapped = try XCTUnwrap(backup.keyEnvelopeWrappedDEK)
        let marker = try XCTUnwrap(backup.keyEnvelopeKDFData?.first)
        let password = Array(expected.masterPassword.utf8)

        XCTAssertThrowsError(
            try ZenVaultKDF.deriveWrapKey(marker: marker, passwordUTF8: password, salt: salt),
            "the correct password alone must not derive a marker-4 wrap key"
        )

        let wrongKey = try ZenVaultKDF.deriveWrapKey(
            marker: marker, passwordUTF8: password, salt: salt,
            secretKeyNormalized: ZenVaultKDF.normalizeSecretKey("AAAA-BBBB-CCCC-DDDD-EEEE-FFFF-GG"))
        XCTAssertThrowsError(try ZenVaultKDF.openDEK(wrapped, using: wrongKey),
                             "a wrong Secret Key must fail closed, not open the vault")
    }

    /// A Kit typed with its printed dashes must derive the same key as one pasted bare.
    func testSecretKeyNormalisationIsFormatInsensitive() throws {
        let (backup, expected) = try load("secretkey-")
        let salt = try XCTUnwrap(backup.keyEnvelopeSalt)
        let wrapped = try XCTUnwrap(backup.keyEnvelopeWrappedDEK)
        let marker = try XCTUnwrap(backup.keyEnvelopeKDFData?.first)
        let raw = try XCTUnwrap(expected.secretKey)

        for variant in [raw, raw.replacingOccurrences(of: "-", with: ""), raw.lowercased(),
                        raw.replacingOccurrences(of: "-", with: " ")] {
            let key = try ZenVaultKDF.deriveWrapKey(
                marker: marker, passwordUTF8: Array(expected.masterPassword.utf8), salt: salt,
                secretKeyNormalized: ZenVaultKDF.normalizeSecretKey(variant))
            XCTAssertNoThrow(try ZenVaultKDF.openDEK(wrapped, using: key),
                             "Secret Key written as \(variant) should still open the vault")
        }
    }

    /// A wrong password must fail closed at every tier, never open something.
    func testWrongPasswordFailsClosedAtEveryTier() throws {
        for name in ["", "adaptive-"] {
            let (backup, _) = try load(name)
            let salt = try XCTUnwrap(backup.keyEnvelopeSalt)
            let wrapped = try XCTUnwrap(backup.keyEnvelopeWrappedDEK)
            let marker = try XCTUnwrap(backup.keyEnvelopeKDFData?.first)
            let key = try ZenVaultKDF.deriveWrapKey(
                marker: marker, passwordUTF8: Array("definitely not the password".utf8), salt: salt)
            XCTAssertThrowsError(try ZenVaultKDF.openDEK(wrapped, using: key), "marker \(marker)")
        }
    }

    /// The AAD is part of the on-disk format; its exact shape is not free to change.
    func testPayloadAADShapeIsStable() {
        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        XCTAssertEqual(
            String(data: ZenVaultKDF.itemPayloadAAD(id: id, typeRaw: "webLogin"), encoding: .utf8),
            "zpaad1:aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee:webLogin"
        )
    }

    /// An unknown marker must be refused by name rather than silently derived down some default path.
    func testUnknownMarkerIsRefused() {
        XCTAssertThrowsError(
            try ZenVaultKDF.deriveWrapKey(marker: 99, passwordUTF8: Array("x".utf8), salt: Data(repeating: 1, count: 16))
        )
    }
}
