import XCTest
@testable import Card_iOS

/// The card view remembers the scanner it opened, so setting the card up again can close it.
@MainActor
final class ScannerTrackingTests: XCTestCase {
    func testTeardownForgetsTheOpenScanner() {
        let view = TapCardView()
        let scanner = TapScannerViewController()
        view.cardScanner = scanner

        view.teardown()

        XCTAssertNil(view.cardScanner, "the scanner of the last payment is let go")
    }

    func testASecondTapWhileAScannerIsOpenIsIgnored() {
        let view = TapCardView()
        view.presentScannerIn = UIViewController()
        let open = TapScannerViewController()
        view.cardScanner = open

        view.scanCard()

        XCTAssertTrue(view.cardScanner === open, "no second scanner is created")
    }

    func testTheScannerIsForgottenOnceItIsReleased() {
        let view = TapCardView()
        autoreleasepool {
            let scanner = TapScannerViewController()
            view.cardScanner = scanner
        }
        XCTAssertNil(view.cardScanner, "a closed scanner does not block the next one")
    }
}
