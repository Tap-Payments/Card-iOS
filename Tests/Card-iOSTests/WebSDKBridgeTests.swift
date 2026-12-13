import XCTest
import WebKit
@testable import Card_iOS

/// The card page gets values from the SDK as JSON literals, never as script source.
@MainActor
final class WebSDKBridgeTests: XCTestCase {
    /// The payload the penetration test used through the old IP lookup, plus characters that break
    /// a hand-quoted JavaScript string.
    private let hostile = [
        "1.2.3.4');document.body.style.background='red';('",
        "\"; document.title = 'pwned'; //",
        "back\\slash",
        "line\nbreak and \u{2028} and \u{2029}",
        "</script><script>alert(1)</script>",
    ]

    func testLiteralsDecodeToTheSameValue() throws {
        for value in hostile {
            let literal = try XCTUnwrap(TapCardView.jsLiteral(value))
            let decoded = try JSONSerialization.jsonObject(with: Data(literal.utf8), options: [.fragmentsAllowed])
            XCTAssertEqual(decoded as? String, value)
            XCTAssertFalse(literal.contains("\u{2028}") || literal.contains("\u{2029}"),
                           "U+2028 and U+2029 are escaped")
        }
        let card = try XCTUnwrap(TapCardView.jsLiteral(["cardNumber": hostile[0], "cvv": "123"]))
        let decodedCard = try JSONSerialization.jsonObject(with: Data(card.utf8)) as? [String: String]
        XCTAssertEqual(decodedCard, ["cardNumber": hostile[0], "cvv": "123"])
    }

    func testValuesThatAreNotJSONAreRefused() {
        XCTAssertNil(TapCardView.jsLiteral(Date()))
        XCTAssertNil(TapCardView.jsLiteral(Double.nan))
    }

    func testThePageReceivesTheValuesAndRunsNoneOfThem() async throws {
        let view = TapCardView()
        let webView = try XCTUnwrap(view.webView)
        let waiter = LoadWaiter()
        webView.navigationDelegate = waiter
        webView.loadHTMLString("""
            <html><body><script>
            window.received = [];
            window.fillCardInputs = function (card) { window.received.push(card); };
            window.loadAuthentication = function (url) { window.received.push(url); };
            window.generateTapToken = function () { window.received.push('token'); };
            </script></body></html>
            """, baseURL: URL(string: "https://card.test/"))
        try await waiter.finished()

        view.fillCardInputs(cardNumber: hostile[0], expiryDate: hostile[1], cvv: hostile[2], cardHolderName: hostile[3])
        view.passRedirectionDataToSDK(rediectionUrl: hostile[4])
        view.generateTapToken()

        let json = try await poll(webView, "window.received.length === 3 ? JSON.stringify(window.received) : null")
        let received = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [Any])
        XCTAssertEqual(received[0] as? [String: String], ["cardNumber": hostile[0],
                                                          "expiryDate": hostile[1],
                                                          "cvv": hostile[2],
                                                          "cardHolderName": hostile[3]])
        XCTAssertEqual(received[1] as? String, hostile[4])
        XCTAssertEqual(received[2] as? String, "token")

        let sideEffects = try await poll(webView, "JSON.stringify([document.body.style.background, document.title])")
        XCTAssertEqual(sideEffects, "[\"\",\"\"]", "none of the values ran as script")
    }

    // MARK: - Helpers

    /// Evaluates `script` until it returns a string, for up to 5 seconds. Uses the Objective-C
    /// `evaluateJavaScript`, so the tests run on iOS 18 as well.
    private func poll(_ webView: WKWebView, _ script: String) async throws -> String {
        for _ in 0..<50 {
            if let value = try await evaluate(webView, script) as? String { return value }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("timed out waiting for: \(script)")
        return ""
    }

    private func evaluate(_ webView: WKWebView, _ script: String) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript(script) { value, error in
                if let error = error { continuation.resume(throwing: error) } else { continuation.resume(returning: value) }
            }
        }
    }
}

private final class LoadWaiter: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Error>?
    private var outcome: Result<Void, Error>?

    func finished() async throws {
        if let outcome = outcome { return try outcome.get() }
        try await withCheckedThrowingContinuation { continuation = $0 }
    }

    private func finish(_ outcome: Result<Void, Error>) {
        if let continuation = continuation {
            continuation.resume(with: outcome)
            self.continuation = nil
        } else {
            self.outcome = outcome
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(.success(())) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(.failure(error)) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(.failure(error)) }
}
