//
//  TapCardView+SdkEvents.swift
//  Card-iOS
//
//  The events the page fires over `tapButtonSDK://`, and what each one means for the merchant's
//  delegate.
//

import Foundation
import UIKit
import WebKit
import SharedDataModels_iOS

/// Handles the events the page fires
extension TapCardView {

    /// Handles the events fired over the `tapButtonSDK://` scheme
    /// - Parameter url: The url the web sdk tried to navigate to
    /// - Returns: Whether the url was one of the events handled here
    internal func handleWebSdkCallback(url:URL) -> Bool {
        switch url.absoluteString {
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onReady.rawValue):
            handleOnReady()
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onError.rawValue):
            delegate?.onError?(data: tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: true))
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onSuccess.rawValue):
            delegate?.onSuccess?(data: tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: true))
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onCancel.rawValue):
            // The payer canceled from inside the page itself, as Pay-Button reports it
            delegate?.onCanceled?()
        default:
            return false
        }
        return true
    }

    /// Will do needed logic post getting a message from the web sdk that it is ready to be displayd
    internal func handleOnReady() {
        // Give a moment for the iFrame to be fully rendered
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500)) {
            self.delegate?.onReady?()
            self.prefillCardData()
        }
    }

    /// Will check if card number and expiry are passed by merchant, will ask the web sdk to fill them in
    internal func prefillCardData() {
        guard cardNumber.count > 6 else {
            cardNumber = ""
            cardExpiry = ""
            return
        }
        webView?.evaluateJavaScript("window.fillCardInputs({cardNumber: '\(cardNumber)',expiryDate: '\(cardExpiry)',cvv: '',cardHolderName: ''})")
        cardNumber = ""
        cardExpiry = ""
    }
}
