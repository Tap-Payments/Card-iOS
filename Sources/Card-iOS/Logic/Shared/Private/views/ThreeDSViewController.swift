//
//  ThreeDSViewController.swift
//  Card-iOS
//
//  Created by Osama Rabie on 12/09/2023.
//

import UIKit
import WebKit
import SwiftEntryKit
import SharedDataModels_iOS

/// The 3ds page, shown as a `SwiftEntryKit` entry over the card's own screen through
/// `TapBrowserChrome` rather than presented as a separate view controller
class ThreeDSView: UIView {

    /// The web view used to render the 3ds page
    var webView: WKWebView?
    /// The details containitng both threeds and redirect urls
    var cardRedirectionData:CardRedirection = .init()
    /// The timer used to check if no redirection is being called for a while
    var timer: Timer?
    /// The delay that we should wait for to decide if it is idle in seonds
    var delayTime:CGFloat = 1.000
    /// A custom action block to execute when nothing else being loaded for a while
    var idleForWhile:()->() = {}
    /// A custom action block to execute when the 3ds page reached the url the card form waits for
    var redirectionReached:(String)->() = { _ in }
    /// A custom action block to execute when the user cancels the authentication
    var threeDSCanceled:()->() = {}
    /// The powered by tap view
    var poweredByTapView:PoweredByTapView = .init(frame: .zero)
    /// Represents the locale needed to render the powered by tap view with
    var selectedLocale:String = "en" {
        didSet{
            self.poweredByTapView.selectedLocale = selectedLocale
        }
    }

    //MARK: - Init methods
    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        commonInit()
    }

    //MARK: - Private methods
    /// Used as a consolidated method to do all the needed steps upon creating the view
    private func commonInit() {
        themeController()
        themeWebView()
        TapBrowserChrome.install(webView: webView!, bar: poweredByTapView, in: self)
        poweredByTapView.backButtonClicked = {
            self.threeDSCanceled()
        }
    }


    /// Starts loading the urls
    func startLoading() {
        guard let url = ThreeDSView.secureURL(from: cardRedirectionData.threeDsUrl) else { return }
        webView?.load(URLRequest(url: url))
    }
    
    /// - Returns: the 3DS page url when it parses and is https; the issuer's page can be on any host.
    static func secureURL(from string:String?) -> URL? {
        guard let string = string, let url = URL(string: string),
              url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }
}


// MARK: - UI & Constraints
extension ThreeDSView {
    /// Applies theme on controller level
    func themeController() {
        TapBrowserChrome.applyBackground(to: self)
    }

    /// Applies theme on web view level
    func themeWebView() {
        let configuration = WKWebViewConfiguration()
        configuration.tap_disableZoom()

        webView = .init(frame: .zero, configuration: configuration)
        webView?.tap_allowInspectionInDebugBuilds()
        TapBrowserChrome.style(webView!)
        webView?.scrollView.delegate = self
        webView?.navigationDelegate = self
    }
}

// MARK: - ScrollView delegate
extension ThreeDSView: UIScrollViewDelegate {
    /// Prevents auto zoom when focusing a field in the web view
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return nil
    }
}

// MARK: - WebView delegate
extension ThreeDSView: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // The card form names the query parameter it waits for, ex `auth_payer`. Landing on a url
        // that carries it ends the authentication, and the whole url is handed back
        if let requestURL:URL = navigationAction.request.url,
           let triggerKeyword:String = cardRedirectionData.keyword,
           let waitedKeyword:String = triggeringValue(from: requestURL, with: triggerKeyword),
           !waitedKeyword.isEmpty {
            self.redirectionReached(requestURL.absoluteString)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let timer = timer {
            timer.invalidate()
        }

        timer = Timer.scheduledTimer(withTimeInterval: delayTime, repeats: false, block: { (timer) in
            timer.invalidate()
            self.idleForWhile()
        })
    }

    func triggeringValue(from url:URL, with triggeringKeyword:String) -> String? {
        return tap_extractDataFromUrl(url,for:triggeringKeyword, shouldBase64Decode: false)
    }
}


/// How main's 3ds flow presents the page, copied as it is on main
extension ThreeDSView {
    func swiftEntryAttributes() -> EKAttributes {
        
        var attributes = EKAttributes.bottomFloat
        attributes.entryBackground = .clear
        attributes.screenBackground = .color(color: .init(light: .init(white: 0, alpha: 0.6), dark: .init(red: 0.108, green: 0.108, blue: 0.108, alpha: 0.75)))//.visualEffect(style: .standard)
        attributes.displayDuration = .infinity
        //attributes.popBehavior = .animated(animation: .init(fade: .init(from: 0, to: 1, duration: 2.0, delay: 2.0)))
        attributes.entranceAnimation = .init(translate: .init(duration: 0.35))
        attributes.shadow = .active(with: .init(color: .black, opacity: 0.25, radius: 5, offset: .zero))
        attributes.name = "TapOtpCodeWebEntry"
        // Give the entry the width of the screen minus 20pts from each side, the height is decided by the content's contraint's
        attributes.positionConstraints.size = .init(width: .fill, height: .ratio(value: 0.90))//.constant(value: 500))
        attributes.entryInteraction = .absorbTouches
        attributes.screenInteraction = .forward
        attributes.roundCorners = .all(radius: 8)
        attributes.positionConstraints.verticalOffset = -50
        //attributes.positionConstraints.hasVerticalOffset = false
        attributes.positionConstraints.safeArea = .overridden
        attributes.scroll = .enabled(swipeable: false, pullbackAnimation: .jolt)
        //attributes.entranceAnimation = .init(
          //  fade: .init(from: 0.5, to: 1, duration: 0.5))
        
        //attributes.exitAnimation = .init(
          //  fade: .init(from: 1, to: 0.5, duration: 0.5))

        return attributes
    }
}
