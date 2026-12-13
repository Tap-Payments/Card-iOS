import XCTest
import WebKit
@testable import Card_iOS

@MainActor
final class CopyCutGuardTests: XCTestCase {
    /// A field in the page and one in an iframe, like the card form, whose fields are in an iframe.
    private let page = """
    <html><body>
    <input id="field" value="12/30">
    <iframe id="child" srcdoc="<input id='field' value='123'>"></iframe>
    </body></html>
    """

    func testBlocksCopyAndCutInThePageAndItsIframeByDefault() async throws {
        let view = TapCardView()
        XCTAssertTrue(view.disableCopyAndCut)
        try await load(page, in: view)

        let copy = try await cancelled("copy", in: view)
        let cut = try await cancelled("cut", in: view)
        let paste = try await cancelled("paste", in: view)
        XCTAssertEqual(copy, [true, true], "copy is cancelled in the page and in the iframe")
        XCTAssertEqual(cut, [true, true], "cut is cancelled in the page and in the iframe")
        XCTAssertEqual(paste, [false, false], "paste is left alone")
    }

    func testLeavesCopyAndCutAloneWhenTurnedOff() async throws {
        let view = TapCardView()
        view.disableCopyAndCut = false
        try await load(page, in: view)

        let copy = try await cancelled("copy", in: view)
        let cut = try await cancelled("cut", in: view)
        XCTAssertEqual(copy, [false, false])
        XCTAssertEqual(cut, [false, false])
    }

    func testTurningItOnAgainAddsTheScriptOnce() throws {
        let view = TapCardView()
        view.disableCopyAndCut = false
        view.disableCopyAndCut = true
        view.disableCopyAndCut = true
        let scripts = try XCTUnwrap(view.webView).configuration.userContentController.userScripts
        XCTAssertEqual(scripts.count, 1)
        XCTAssertFalse(scripts[0].isForMainFrameOnly, "the card fields are in an iframe")
    }

    // MARK: - Helpers

    private func load(_ html: String, in view: TapCardView) async throws {
        let webView = try XCTUnwrap(view.webView)
        let waiter = LoadWaiter()
        webView.navigationDelegate = waiter
        webView.loadHTMLString(html, baseURL: URL(string: "https://card.test/"))
        try await waiter.finished()
    }

    /// Fires a cancelable `type` clipboard event at the field in the page and at the one in the iframe,
    /// the way Copy, Cut and Paste in the selection menu do, and tells for each whether it was cancelled.
    private func cancelled(_ type: String, in view: TapCardView) async throws -> [Bool] {
        let webView = try XCTUnwrap(view.webView)
        // The Objective-C evaluateJavaScript, so the tests run on iOS 18 too: the Swift
        // callAsyncJavaScript links libswiftWebKit.dylib, which iOS 18 doesn't have.
        let typeLiteral = try XCTUnwrap(TapCardView.jsLiteral(type))
        let script = """
            (function (type) {
              function fire(doc) {
                const event = new ClipboardEvent(type, { bubbles: true, cancelable: true });
                doc.getElementById('field').dispatchEvent(event);
                return event.defaultPrevented;
              }
              return JSON.stringify([fire(document), fire(document.getElementById('child').contentDocument)]);
            })(\(typeLiteral))
            """
        let json: String = try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript(script) { value, error in
                if let error = error { continuation.resume(throwing: error) } else { continuation.resume(returning: value as? String ?? "") }
            }
        }
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [Bool])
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
