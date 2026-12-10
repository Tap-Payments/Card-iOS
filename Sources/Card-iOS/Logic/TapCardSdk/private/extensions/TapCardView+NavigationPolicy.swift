//
//  TapCardView+NavigationPolicy.swift
//  Card-iOS
//
//  Every navigation the web sdk attempts comes through here first. A url is either an event the
//  page is firing at us, an event from the card form inside it, or a real page to load, and this
//  is what tells them apart and hands each one to its own handler.
//

import Foundation
import UIKit
import WebKit
import SharedDataModels_iOS

/// Keeps the card form from scrolling inside its own frame
extension TapCardView:UIScrollViewDelegate {
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        scrollView.contentOffset = .zero
    }
}

/// Decides what to do with every navigation the web sdk attempts
extension TapCardView:WKNavigationDelegate {

    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        var action: WKNavigationActionPolicy?

        defer {
            decisionHandler(action ?? .allow)
        }

        guard let url = navigationAction.request.url else { return }
        print("navigationAction", url.absoluteString)

        // The scheme is the only part a url parser is allowed to case fold, so match it case insensitively
        let lowercasedUrl:String = url.absoluteString.lowercased()
        let isWebSdkCallback:Bool = lowercasedUrl.hasPrefix(CallBackSchemeEnum.webSdkScheme.lowercased())
        let isCardWebSdkCallback:Bool = lowercasedUrl.hasPrefix(CallBackSchemeEnum.cardWebSdkScheme.lowercased())

        // A real page to load, nothing for us to handle. Matching event names on these as well would
        // take any page with `onSuccess` or `onError` in its url for an event
        guard isWebSdkCallback || isCardWebSdkCallback else { return }
        // An event, not a page, so the web view must not try to load it
        action = .cancel

        // Each event goes to the handler of the scheme it came on first. Until it is confirmed which
        // scheme the page fires each event on, the other handler gets a turn as well, so no event is
        // dropped for arriving on the scheme it was not expected on
        if isWebSdkCallback {
            _ = handleWebSdkCallback(url: url) || handleCardWebSdkCallback(url: url)
        } else {
            _ = handleCardWebSdkCallback(url: url) || handleWebSdkCallback(url: url)
        }
    }
}
