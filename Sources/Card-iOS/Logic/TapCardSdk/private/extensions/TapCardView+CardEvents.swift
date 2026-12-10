//
//  TapCardView+CardEvents.swift
//  Card-iOS
//
//  The events the card form fires over `tapCardWebSDK://`, ex the form resizing itself or a card
//  being identified. Its own scheme, so its own handler.
//

import Foundation
import UIKit
import WebKit
import SharedDataModels_iOS

/// Handles the events the card form fires
extension TapCardView {

    /// Handles the events fired over the `tapCardWebSDK://` scheme
    /// - Parameter url: The url the web sdk tried to navigate to
    /// - Returns: Whether the url was one of the events handled here
    internal func handleCardWebSdkCallback(url:URL) -> Bool {
        switch url.absoluteString {
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onFocus.rawValue):
            delegate?.onFocus?()
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onBinIdentification.rawValue):
            delegate?.onBinIdentification?(data: tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: true))
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onInvalidInput.rawValue):
            delegate?.onInvalidInput?(invalid: Bool(tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: true).lowercased()) ?? false)
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onPasskeyRedirect.rawValue):
            // The browser normally takes this one, the session claims the scheme and never lets it
            // reach the web view. It lands here when the page bounces to it from inside the form
            NSLog("TapCard: a passkey callback arrived in the web view, \(url.absoluteString)")
            threeDSPasskeySession?.handleCallback(url: url)
        case _ where url.absoluteString.contains(CallBackSchemeEnum.on3dsRedirect.rawValue):
            handleRedirection(data: tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: true))
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onScannerClick.rawValue):
            delegate?.onScannerClick?()
            // The sdk answers this itself rather than leaving the merchant to open a camera
            scanCard()
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onChangeSaveCardLater.rawValue):
            delegate?.onChangeSaveCard?(enabled: Bool(tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: true).lowercased()) ?? false)
        case _ where url.absoluteString.contains(CallBackSchemeEnum.onHeightChange.rawValue):
            // The height comes as a plain number, not as a base64 encoded json
            // A report that is not a number puts the card back to its default height, as before
            let height:Double? = Double(tap_extractDataFromUrl(url, for: "data", shouldBase64Decode: false))
            self.changeHeight(to: height)
        default:
            return false
        }
        return true
    }
}
