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
    
    /// The schemes the web sdk fires its events over, lowercased
    internal static let webSdkCallbackSchemes:[String] = ["tapbuttonsdk://", "tapcardwebsdk://"]
    
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        var action: WKNavigationActionPolicy?
        
        defer {
            decisionHandler(action ?? .allow)
        }
        
        guard let url = navigationAction.request.url else { return }
        print("navigationAction", url.absoluteString)
        
        // Same as Pay-Button-iOS. The page the config api answers with fires its shared events over
        // `tapbuttonsdk://` and the card form's own events over `tapCardWebSDK://`. Only the scheme may be
        // case folded by a url parser, so it is matched case insensitively
        let lowercasedUrl:String = url.absoluteString.lowercased()
        let isWebSdkCallback:Bool = TapCardView.webSdkCallbackSchemes.contains { lowercasedUrl.hasPrefix($0) }
        
        // Anything else is a real page to load
        guard isWebSdkCallback else { return }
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
