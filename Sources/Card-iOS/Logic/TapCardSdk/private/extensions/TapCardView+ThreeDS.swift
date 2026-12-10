//
//  TapCardView+ThreeDS.swift
//  Card-iOS
//
//  Everything that runs an authentication .. the card form's 3ds page, the passkey that has to
//  leave the web view for safari, and handing the answer back to the card form.
//

import Foundation
import UIKit
import WebKit
import SharedDataModels_iOS

/// Runs the authentications the card form asks for
extension TapCardView {

    /// Starts the 3ds authentication the card form asked for: load `threeDsUrl`, watch the loaded
    /// pages for `keyword`, then hand the whole url back
    /// - Parameter data: The decoded json the card form sent with `on3dsRedirect`
    internal func handleRedirection(data:String) {
        NSLog("TapCard: the card form asked for 3ds")
        // Let the merchant see it either way, some integrators drive their own ui from it
        delegate?.onThreeDSRedirect?(data: data)

        // Make sure we have what it takes to run the process
        guard let cardRedirection:CardRedirection = try? CardRedirection(data),
              let threeDsUrl:String = cardRedirection.threeDsUrl, !threeDsUrl.isEmpty,
              let _:String = cardRedirection.redirectUrl else {
            // This means, there is such an error from the integration with web sdk
            delegate?.onError?(data: "Failed to start authentication process")
            return
        }

        // Kept so a passkey that comes back later still knows the return url
        lastCardRedirection = cardRedirection

        // An ACS that asks for a passkey can not run in a web view, it has no navigator.credentials.
        // Hand the whole process over to the system browser instead
        if TapCardView.requiresSystemBrowser(threeDsUrl: threeDsUrl, key: cardRedirection.keyword) {
            startFidoAuthentication(with: cardRedirection)
            return
        }

        // This means we are ok to start the authentication process
        threeDsView = .init(frame: .zero)
        threeDsView?.cardRedirectionData = cardRedirection
        // Set the selected card locale for correct semantic rendering
        threeDsView?.selectedLocale = getCardLocale()
        // The back button stays either way, only the logo answers to `powered`
        threeDsView?.poweredByTapView.showsPoweredByTapImage = cardRedirection.powered ?? true
        // The back button
        threeDsView?.threeDSCanceled = {
            self.threeDsView = nil
            TapBrowserChrome.dismiss(name: TapBrowserChrome.threeDSEntryName) {
                DispatchQueue.main.async {
                    self.handleCardAuthenticationCanceled()
                }
            }
        }
        // The 3ds page landed on the url the card form waits for
        threeDsView?.redirectionReached = { redirectionUrl in
            self.threeDsView = nil
            TapBrowserChrome.dismiss(name: TapBrowserChrome.threeDSEntryName) {
                DispatchQueue.main.async {
                    self.passRedirectionDataToSDK(rediectionUrl: redirectionUrl)
                }
            }
        }
        // Shown once the content loaded in the background has gone quiet
        threeDsView?.idleForWhile = {
            self.threeDsView?.idleForWhile = {}
            DispatchQueue.main.async {
                guard let threeDsView = self.threeDsView else { return }
                TapBrowserChrome.present(threeDsView, name: TapBrowserChrome.threeDSEntryName) {
                    // Swiped away or tapped outside, the payer saying what the back button says
                    self.threeDsView = nil
                    self.handleCardAuthenticationCanceled()
                }
            }
        }
        // Tell it to start rendering 3ds content in background
        threeDsView?.startLoading()
    }

    /// Tells the card form the payer finished authenticating.
    ///
    /// `window.CardSDK` talks to the card iframe directly, so it is preferred, and the page's own
    /// `window.loadAuthentication` is kept as a fallback
    /// - Parameter rediectionUrl: The whole url the 3ds page landed on
    internal func passRedirectionDataToSDK(rediectionUrl:String) {
        NSLog("TapCard: handing the card form \(rediectionUrl)")
        // Keep the url safe to drop inside a single quoted js string
        let escapedUrl:String = rediectionUrl
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        let javaScript:String = """
        (function() {
            var authenticationUrl = '\(escapedUrl)';
            if (window.CardSDK && typeof window.CardSDK.loadAuthentication === 'function') {
                window.CardSDK.loadAuthentication(authenticationUrl);
                return 'CardSDK';
            }
            if (typeof window.loadAuthentication === 'function') {
                window.loadAuthentication(authenticationUrl);
                return 'window';
            }
            return 'none';
        })()
        """
        webView?.evaluateJavaScript(javaScript) { result, error in
            // `none` means the page has neither function, so nobody is left to finish the authentication
            NSLog("TapCard: loadAuthentication handled by \(result ?? "nil") \(error?.localizedDescription ?? "")")
        }
    }

    /// The payer backed out of the 3ds page. The merchant gets `onCanceled`, and the `onError` with the
    /// same text as before, as merchants already read that one to spot a cancel. The card form is asked
    /// to drop the pending authentication instead of being reloaded, so what the payer typed stays
    internal func handleCardAuthenticationCanceled() {
        NSLog("TapCard: the payer canceled the 3ds")
        delegate?.onCanceled?()
        delegate?.onError?(data: "Payer canceled three ds process")
        let javaScript:String = """
        (function() {
            if (window && typeof window.cancelAuthentication === 'function') {
                window.cancelAuthentication();
                return 'window';
            }
            if (typeof window.cancel === 'function') {
                window.cancel();
                return 'cancel';
            }
            return 'none';
        })()
        """
        webView?.evaluateJavaScript(javaScript)
    }

    //MARK: - Passkey

    /// Decides whether the authentication has to leave the web view. An ACS url that advertises a
    /// passkey challenge can not run inside `WKWebView`, it does not expose `navigator.credentials`
    /// - Parameter threeDsUrl: The ACS page coming from the redirection details
    /// - Parameter key: The keyword the card form waits for
    /// - Returns: True when the process belongs in the system browser
    internal static func requiresSystemBrowser(threeDsUrl:String?, key: String?) -> Bool {
        guard let threeDsUrl:String = threeDsUrl else { return false }
        guard let key:String = key else { return false }
        return threeDsUrl.contains("passkey") && key == "auth_payer"
    }

    /// Runs the authentication inside the system browser, which unlike `WKWebView` can execute
    /// `navigator.credentials` and therefore serve a passkey challenge
    /// - Parameter cardRedirection: The validated redirection details
    internal func startFidoAuthentication(with cardRedirection:CardRedirection) {
        // One authentication, one browser. The card form can announce the same challenge more than
        // once, and a second session would put a second safari over the first
        guard threeDSPasskeySession == nil else {
            NSLog("TapCard: a passkey is already running, ignoring this one")
            NSLog("TapCard: it was for \(cardRedirection.threeDsUrl ?? "nil")")
            return
        }

        NSLog("TapCard: running the passkey in ASWebAuthenticationSession")
        let passkeySession:ThreeDSPasskeySession = .init()
        passkeySession.delegate = self
        threeDSPasskeySession = passkeySession

        // The session claims the scheme itself, so nothing is declared in the host app. The return
        // page has to bounce to it, ex tapCardWebSDK://onPasskeyRedirect?data=...
        let callbackScheme:String = CallBackSchemeEnum.cardWebSdkScheme
            .replacingOccurrences(of: "://", with: "")

        passkeySession.start(threeDsUrl: cardRedirection.threeDsUrl,
                             redirectUrl: cardRedirection.redirectUrl ?? TapCardView.threeDSCallback.httpsReturnUrl,
                             callbackScheme: callbackScheme,
                             keyword: cardRedirection.keyword,
                             in: window)
    }
}

/// Receives the outcome of a passkey authentication that ran in the system browser
extension TapCardView: ThreeDSPasskeySessionDelegate {

    /// The browser came back, hand the url over to the card form
    func threeDSPasskeySession(_ session: ThreeDSPasskeySession, didSucceedWith redirectionUrl: String) {
        NSLog("TapCard: the passkey came back on \(redirectionUrl)")
        threeDSPasskeySession = nil
        passRedirectionDataToSDK(rediectionUrl: redirectionUrl)
    }

    /// The payer closed the browser before finishing, the same as backing out of the 3ds page
    func threeDSPasskeySessionDidCancel(_ session: ThreeDSPasskeySession) {
        threeDSPasskeySession = nil
        handleCardAuthenticationCanceled()
    }

    /// The process could not be completed, treat it the same as a failed start
    func threeDSPasskeySession(_ session: ThreeDSPasskeySession, didFailWith error: Error) {
        NSLog("TapCard: the passkey failed, \(error.localizedDescription)")
        threeDSPasskeySession = nil
        delegate?.onError?(data: "Failed to start authentication process")
    }
}
