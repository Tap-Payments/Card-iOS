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
