//
//  PreloadTests.swift
//  Card-iOSTests
//
//  A preloaded form is handed to the card view that asks with equal values, once, and replays
//  what it said while it waited.
//

import XCTest
@testable import Card_iOS

@MainActor
final class PreloadTests: XCTestCase {

    private let config: [String: Any] = ["operator": ["publicKey": "pk_test_preload"],
                                         "merchant": ["id": "1"],
                                         "order": ["amount": 1, "currency": "KWD"]]

    override func tearDown() {
        TapCardPreload.drop()
        super.tearDown()
    }

    private func request(_ config: [String: Any], number: String = "", expiry: String = "", copy: Bool = true) -> TapCardPreloadRequest {
        .init(configDict: config, cardNumber: number, cardExpiry: expiry, disableCopyAndCut: copy)
    }

    func testEqualValuesMatchAndAnyDifferenceDoesNot() {
        XCTAssertTrue(request(config).matches(request(config)))
        var otherAmount = config
        otherAmount["order"] = ["amount": 2, "currency": "KWD"]
        XCTAssertFalse(request(config).matches(request(otherAmount)))
        XCTAssertFalse(request(config).matches(request(config, number: "4242424242424242")))
        XCTAssertFalse(request(config).matches(request(config, expiry: "01/39")))
        XCTAssertFalse(request(config).matches(request(config, copy: false)))
    }

    func testNothingToClaimWithoutAPreload() {
        XCTAssertNil(TapCardPreload.claim(by: TapCardView(), with: request(config)))
    }

    func testAPreloadIsUsedOnceAndOnlyWithEqualValues() {
        TapCardPreload.start(request(config))
        XCTAssertNotNil(TapCardPreload.current)
        XCTAssertNotNil(TapCardPreload.claim(by: TapCardView(), with: request(config)))
        XCTAssertNil(TapCardPreload.current, "a preloaded form is used once")
        XCTAssertNil(TapCardPreload.claim(by: TapCardView(), with: request(config)))
    }

    func testOtherValuesDropThePreload() {
        TapCardPreload.start(request(config))
        XCTAssertNil(TapCardPreload.claim(by: TapCardView(), with: request(config, number: "4242424242424242")))
        XCTAssertNil(TapCardPreload.current, "the card view's own values win, the preload is dropped")
    }

    func testAFailedPreloadIsNotHandedOver() {
        TapCardPreload.start(request(config))
        TapCardPreload.current?.onError(data: "{\"error\":\"network\"}")
        XCTAssertNil(TapCardPreload.claim(by: TapCardView(), with: request(config)))
    }

    func testTheCardViewShowsThePreloadAndGetsItsEventsInOrder() {
        TapCardPreload.start(request(config))
        let preload = try! XCTUnwrap(TapCardPreload.current)
        // What the form says while nobody shows it yet
        preload.onReady()
        preload.onBinIdentification(data: "{\"card_brand\":\"VISA\"}")
        preload.onInvalidInput(invalid: false)

        let recorder = RecordingDelegate()
        let cardView = TapCardView()
        cardView.initTapCardSDK(configDict: config, delegate: recorder)

        XCTAssertTrue(cardView.embeddedPreload === preload)
        XCTAssertTrue(preload.card.superview === cardView, "the preloaded form is shown inside the card view")

        let replayed = expectation(description: "replayed")
        DispatchQueue.main.async { replayed.fulfill() }
        wait(for: [replayed], timeout: 1)
        XCTAssertEqual(recorder.events, ["onReady", "onBinIdentification", "onInvalidInput false"])

        // Later events go straight through
        preload.onSuccess(data: "{\"id\":\"tok_1\"}")
        XCTAssertEqual(recorder.events.last, "onSuccess")
    }

    func testLoadingAnotherConfigurationLetsGoOfThePreloadedForm() {
        TapCardPreload.start(request(config))
        let cardView = TapCardView()
        cardView.initTapCardSDK(configDict: config, delegate: RecordingDelegate())
        let preloadedCard = try! XCTUnwrap(cardView.embeddedPreload?.card)

        var other = config
        other["order"] = ["amount": 5, "currency": "KWD"]
        cardView.initTapCardSDK(configDict: other, delegate: RecordingDelegate())
        XCTAssertNil(cardView.embeddedPreload)
        XCTAssertNil(preloadedCard.superview)
        XCTAssertEqual(cardView.webView?.isHidden, false, "the card view shows its own form again")
    }
}

private final class RecordingDelegate: NSObject, TapCardViewDelegate {
    var events: [String] = []
    func onReady() { events.append("onReady") }
    func onBinIdentification(data: String) { events.append("onBinIdentification") }
    func onInvalidInput(invalid: Bool) { events.append("onInvalidInput \(invalid)") }
    func onSuccess(data: String) { events.append("onSuccess") }
    func onError(data: String) { events.append("onError") }
}
