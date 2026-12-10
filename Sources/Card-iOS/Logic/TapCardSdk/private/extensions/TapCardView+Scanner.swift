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

    /// Asks for the camera and shows the scanner once it is granted.
    ///
    /// The host app has to carry `NSCameraUsageDescription`, there is no way for a framework to
    /// declare it on its behalf, and ios ends the app rather than the request without it
    internal func scanCard() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self = self else { return }

            guard granted else {
                NSLog("TapCard: the payer did not allow the camera, there is nothing to scan with")
                DispatchQueue.main.async {
                    self.delegate?.onError?(data: "{\"error\":\"The user didn't approve accessing the camera.\"}")
                }
                return
            }

            DispatchQueue.main.async {
                // The controller the merchant passed first, then the one holding the card, then
                // whatever is on top of the app, as Pay-Button finds its own
                guard let presenter:UIViewController = self.presentScannerIn
                        ?? self.parentViewController
                        ?? UIApplication.shared.topViewController() else {
                    NSLog("TapCard: no view controller to present the scanner from")
                    let error:[String:String] = ["error":"In order to be able to use the scanner, you need to reconfigure the card and pass presentScannerIn"]
                    let errorData:Data? = try? JSONSerialization.data(withJSONObject: error)
                    self.delegate?.onError?(data: errorData.flatMap { String(data: $0, encoding: .utf8) } ?? "In order to be able to use the scanner, you need to reconfigure the card and pass presentScannerIn")
                    return
                }

                let scannerController:TapScannerViewController = .init()
                scannerController.delegate = self
                self.cardScanner = scannerController
                NSLog("TapCard: presenting the card scanner")
                presenter.present(scannerController, animated: true)
            }
        }
    }

    /// Will handle passing the scanned data to the web based sdk
    /// - Parameter with scannedCard: The card data needed to be passed to the web card sdk
    internal func handleScanner(with scannedCard:TapCard) {
        let expiry:String = "\(scannedCard.tapCardExpiryMonth ?? "")/\(scannedCard.tapCardExpiryYear ?? "")"
        fillCardInputs(cardNumber: scannedCard.tapCardNumber ?? "",
                       expiryDate: scannedCard.tapCardExpiryMonth == nil ? "" : expiry,
                       cvv: scannedCard.tapCardCVV ?? "",
                       cardHolderName: scannedCard.tapCardName ?? "")
    }

    /// Types card details into the form.
    ///
    /// The values travel as json rather than being pasted inside quotes, so a name like O'Brien
    /// can not break the call
    internal func fillCardInputs(cardNumber:String, expiryDate:String, cvv:String, cardHolderName:String) {
        let values:[String:String] = ["cardNumber": cardNumber,
                                      "expiryDate": expiryDate,
                                      "cvv": cvv,
                                      "cardHolderName": cardHolderName]

        guard let json:Data = try? JSONSerialization.data(withJSONObject: values),
              let arguments:String = String(data: json, encoding: .utf8) else { return }

        let javaScript:String = """
        (function() {
            var values = \(arguments);
            if (typeof window.fillCardInputs === 'function') {
                window.fillCardInputs(values);
                return 'window';
            }
            if (window.CardSDK && typeof window.CardSDK.fillCardInputs === 'function') {
                window.CardSDK.fillCardInputs(values);
                return 'CardSDK';
            }
            return 'none';
        })()
        """

        NSLog("TapCard: filling the form with the card details")
        webView?.evaluateJavaScript(javaScript) { result, error in
            // `none` means the page has neither function, so the values have nowhere to go
            NSLog("TapCard: fillCardInputs handled by \(result ?? "nil") \(error?.localizedDescription ?? "")")
        }
    }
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
