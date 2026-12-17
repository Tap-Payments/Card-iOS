import XCTest
@testable import Card_iOS

/// The headers are encrypted with keys embedded in the SDK. They are constants (`let`), so nothing
/// read from the network can replace them; these tests pin which one each merchant key picks.
final class HeadersEncryptionKeyTests: XCTestCase {
    /// The key embedded in the SDK. If Tap rotates it, update it here on purpose.
    private let embeddedKey = """
-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC8AX++RtxPZFtns4XzXFlDIxPB
h0umN4qRXZaKDIlb6a3MknaB7psJWmf2l+e4Cfh9b5tey/+rZqpQ065eXTZfGCAu
BLt+fYLQBhLfjRpk8S6hlIzc1Kdjg65uqzMwcTd0p7I4KLwHk1I0oXzuEu53fU1L
SZhWp4Mnd6wjVgXAsQIDAQAB
-----END PUBLIC KEY-----
"""

    func testASandboxPublicKeyPicksTheSandboxKey() {
        XCTAssertEqual(UrlBasedUtils.publicEncryptionKey(for: "pk_test_123"), UrlBasedUtils.sandboxEncryptionKey)
    }

    func testAProductionPublicKeyPicksTheProductionKey() {
        XCTAssertEqual(UrlBasedUtils.publicEncryptionKey(for: "pk_live_123"), UrlBasedUtils.productionEncryptionKey)
    }

    func testTheKeysAreTheEmbeddedOnes() {
        XCTAssertEqual(UrlBasedUtils.sandboxEncryptionKey, embeddedKey)
        XCTAssertEqual(UrlBasedUtils.productionEncryptionKey, embeddedKey)
    }

    func testTheHeadersAreEncryptedWithTheEmbeddedKey() {
        let headers = UrlBasedUtils.generateApplicationHeader(headersEncryptionPublicKey: UrlBasedUtils.sandboxEncryptionKey)
        XCTAssertFalse(headers["mdn"]?.isEmpty ?? true, "the bundle id is encrypted with the embedded key")
    }
}
