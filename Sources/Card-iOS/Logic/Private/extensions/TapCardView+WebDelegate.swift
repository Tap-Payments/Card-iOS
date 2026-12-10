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

    /// The schemes the web sdk fires its events on. The page the config api answers with is the button
    /// page, which fires on `tapButtonSDK://`, and the card form inside it on `tapCardWebSDK://`.
    /// Lowercased, a url parser is allowed to case fold the scheme
    internal static let webSdkCallbackSchemes:[String] = ["tapbuttonsdk://", "tapcardwebsdk://"]

    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        var action: WKNavigationActionPolicy?

        defer {
            decisionHandler(action ?? .allow)
        }

        guard let url = navigationAction.request.url else { return }
        print("navigationAction", url.absoluteString)

        // A real page to load, nothing for us to handle. Matching event names on these as well would
        // take any page with `onSuccess` or `onError` in its url for an event
        let lowercasedUrl:String = url.absoluteString.lowercased()
        guard TapCardView.webSdkCallbackSchemes.contains(where: { lowercasedUrl.hasPrefix($0) }) else { return }
        // An event, not a page, so the web view must not try to load it
        action = .cancel

        switch url.absoluteString {
        case _ where url.absoluteString.contains("onReady"):
            handleOnReady()
            break
        case _ where url.absoluteString.contains("onFocus"):
        //handleRedirection(data: "{\"threeDsUrl\":\"https://www.google.com/?client=safari\", \"redirectUrl\":\"https://sdk.dev.tap.company\",\"keyword\":\"auth_payer\"}")
            delegate?.onFocus?()
            break
        case _ where url.absoluteString.contains("onBinIdentification"):
            delegate?.onBinIdentification?(data: tap_extractDataFromUrl(url.absoluteURL))
            break
        case _ where url.absoluteString.contains("onInvalidInput"):
            delegate?.onInvalidInput?(invalid: Bool(tap_extractDataFromUrl(url.absoluteURL).lowercased()) ?? false)
            break
        case _ where url.absoluteString.contains("onError"):
            delegate?.onError?(data: tap_extractDataFromUrl(url.absoluteURL))
            break
        case _ where url.absoluteString.contains("onSuccess"):
            delegate?.onSuccess?(data: tap_extractDataFromUrl(url.absoluteURL))
            break
        case _ where url.absoluteString.contains("on3dsRedirect"):
            handleRedirection(data: tap_extractDataFromUrl(url.absoluteURL))
            break
        case _ where url.absoluteString.contains("onScannerClick"):
            scanCard()
            break
        case _ where url.absoluteString.contains("onChangeSaveCardLater"):
            delegate?.onChangeSaveCard?(enabled: Bool(tap_extractDataFromUrl(url.absoluteURL).lowercased()) ?? false)
            break
        case _ where url.absoluteString.contains("onHeightChange"):
            
            let height = Double(tap_extractDataFromUrl(url,shouldBase64Decode: false))
            self.changeHeight(to: height)
            break
        default:
            break
        }
    }
}
