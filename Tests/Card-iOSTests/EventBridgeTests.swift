//
//  EventBridgeTests.swift
//  Card-iOSTests
//
//  What may speak for the card form, and where an authentication may end.
//

import XCTest
@testable import Card_iOS

final class EventBridgeTests: XCTestCase {

    func testEventIsReadFromTheHostWhole() {
        let success = URL(string: "tapCardWebSDK://onSuccess?data=b25SZWFkeQ==")!
        XCTAssertEqual(CallBackSchemeEnum.event(from: success), .onSuccess)
        // case does not matter, a name hidden in the payload does not count
        XCTAssertEqual(CallBackSchemeEnum.event(from: URL(string: "tapcardwebsdk://ONREADY")!), .onReady)
        XCTAssertNil(CallBackSchemeEnum.event(from: URL(string: "tapCardWebSDK://notAnEvent?x=onSuccess")!))
    }

    func testEveryEventTheCardFormSendsIsKnown() {
        // The callbacks the card web page fires (mobile/card route)
        let sent = ["onReady", "onFocus", "onBinIdentification", "onValidInput", "onInvalidInput", "onError",
                    "onSuccess", "on3dsRedirect", "onNfcClick", "onScannerClick", "onChangeSaveCardLater", "onHeightChange"]
        for name in sent {
            XCTAssertNotNil(CallBackSchemeEnum.event(from: URL(string: "tapCardWebSDK://\(name)")!), name)
        }
        XCTAssertEqual(CallBackSchemeEnum.event(from: URL(string: "tapCardWebSDK://onValidInput?data=dHJ1ZQ==")!), .onValidInput)
    }

    func testTapUrlsOnly() {
        XCTAssertTrue(TapCardView.isTapURL(URL(string: "https://sdk.tap.company/x")))
        XCTAssertFalse(TapCardView.isTapURL(URL(string: "http://sdk.tap.company/x")))
        XCTAssertFalse(TapCardView.isTapURL(URL(string: "https://tap.company.evil.com/")))
        XCTAssertFalse(TapCardView.isTapURL(URL(string: "https://eviltap.company/")))
        XCTAssertFalse(TapCardView.isTapURL(nil))
    }

    func testAuthenticationMayEndOnlyOnExpectedPages() {
        let card = TapCardView(frame: .zero)
        XCTAssertTrue(card.isAllowedAuthenticationReturn(URL(string: "https://sdk.tap.company/?auth_payer=abc")))
        XCTAssertFalse(card.isAllowedAuthenticationReturn(URL(string: "https://evil.example/?auth_payer=abc")))
        XCTAssertFalse(card.isAllowedAuthenticationReturn(URL(string: "http://sdk.tap.company/")))
        XCTAssertFalse(card.isAllowedAuthenticationReturn(URL(string: "tapCardWebSDK://onPasskeyRedirect")))
        XCTAssertFalse(card.isAllowedAuthenticationReturn(nil))
    }
}
