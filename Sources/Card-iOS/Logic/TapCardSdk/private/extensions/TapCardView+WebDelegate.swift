//
//  TapCardView+WebDelegate.swift
//  TapCardCheckOutKit
//
//  Created by Osama Rabie on 12/09/2023.
//

import Foundation
import UIKit
import WebKit
import SharedDataModels_iOS

extension TapCardView:UIScrollViewDelegate {
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        scrollView.contentOffset = .zero
    }
}

extension TapCardView:WKNavigationDelegate {
    
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        var action: WKNavigationActionPolicy?
        
        defer {
            decisionHandler(action ?? .allow)
        }
        
        guard let url = navigationAction.request.url else { return }
        
        // Events from the card page arrive as tapcardwebsdk:// links. Anything else is a page load:
        // keep the card view on Tap's own pages and never read events out of other urls.
        guard url.scheme?.lowercased() == "tapcardwebsdk" else {
            if navigationAction.targetFrame?.isMainFrame ?? true,
               let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
               !TapCardView.isTapURL(url) {
                action = .cancel
            }
            return
        }
        action = .cancel

        // Only a frame that is itself on a Tap page may speak for the card form. A frame from any
        // other host could otherwise fire `onSuccess` or `onError` at the merchant
        guard TapCardView.isTapURL(navigationAction.sourceFrame.request.url) else {
            tapLog("TapCard: ignored an event from a frame that is not Tap's")
            return
        }

        // The event is the url's host, matched whole. Searching the full url for a name would let
        // a payload that happens to contain another event's name reach the wrong handler
        guard let event:CallBackSchemeEnum = CallBackSchemeEnum.event(from: url) else { return }

        switch event {
        case .onReady:
            handleOnReady()
        case .onFocus:
            delegate?.onFocus?()
        case .onBinIdentification:
            delegate?.onBinIdentification?(data: tap_extractDataFromUrl(url.absoluteURL))
        case .onInvalidInput:
            delegate?.onInvalidInput?(invalid: Bool(tap_extractDataFromUrl(url.absoluteURL).lowercased()) ?? true)
        case .onValidInput:
            // The card form tells valid and invalid apart by the event, merchants by the flag
            delegate?.onInvalidInput?(invalid: false)
        case .onError:
            delegate?.onError?(data: tap_extractDataFromUrl(url.absoluteURL))
        case .onSuccess:
            delegate?.onSuccess?(data: tap_extractDataFromUrl(url.absoluteURL))
        case .on3dsRedirect:
            delegate?.onThreeDSRedirect?(data: tap_extractDataFromUrl(url.absoluteURL))
            handleRedirection(data: tap_extractDataFromUrl(url.absoluteURL))
        case .onScannerClick:
            delegate?.onScannerClick?()
            scanCard()
        case .onChangeSaveCardLater:
            delegate?.onChangeSaveCard?(enabled: Bool(tap_extractDataFromUrl(url.absoluteURL).lowercased()) ?? false)
        case .onHeightChange:
            let height = Double(tap_extractDataFromUrl(url,shouldBase64Decode: false))
            self.changeHeight(to: height)
        case .onCancel, .onPasskeyRedirect, .onNfcClick:
            // Not acted on from the card form's own page. NFC is always off on iOS
            break
        }
    }
}
