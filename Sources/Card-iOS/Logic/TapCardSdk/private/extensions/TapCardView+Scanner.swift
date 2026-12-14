//
//  TapCardView+Scanner.swift
//  Card-iOS
//
//  The card scanner the card form asks for, and typing what it read into the form.
//

import Foundation
import UIKit
import AVFoundation
import SharedDataModels_iOS

/// Runs the card scanner the card form asks for
extension TapCardView {

}

/// Receives what the scanner read
extension TapCardView: TapScannerViewControllerDelegate {

    func cardScanned(with card: TapCard, and scanner: TapScannerViewController) {
        cardScanner = nil
        scanner.dismiss(animated: true) {
            self.handleScanner(with: card)
        }
    }
}
