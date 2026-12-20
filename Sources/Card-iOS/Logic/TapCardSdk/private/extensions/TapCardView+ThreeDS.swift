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

    /// The payer closed safari before finishing a passkey. Answered the way main's 3ds page answers
    /// its back button: the card form is loaded again, and the merchant gets `onCanceled`, then the
    /// `onError` merchants already read to spot a cancel
    internal func handleCardAuthenticationCanceled() {
        tapLog("TapCard: the payer canceled the 3ds")
        cancelAuthenticationInWebSDK()
        delegate?.onCanceled?()
        delegate?.onError?(data: "Payer canceled three ds process")
    }

    /// Tells the card form the authentication is over. The page drops the 3ds it was waiting for,
    /// with no reload: a reload would ask the config api for a new form and clear what was typed.
    /// `cancel` is the older name of the same function, kept by the page for deployed builds
    internal func cancelAuthenticationInWebSDK() {
        callWebSDK("(window.cancelAuthentication || window.cancel)")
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
            tapLog("TapCard: a passkey is already running, ignoring this one")
            tapLog("TapCard: it was for \(cardRedirection.threeDsUrl ?? "nil")")
            return
        }

        tapLog("TapCard: running the passkey in ASWebAuthenticationSession")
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
        tapLog("TapCard: the passkey came back on \(redirectionUrl)")
        threeDSPasskeySession = nil
        // What goes back into the card form has to land on Tap's own return page, or on the return
        // host the card form named. Anything else the browser came back with is not handed over
        guard isAllowedAuthenticationReturn(URL(string: redirectionUrl)) else {
            tapLog("TapCard: the passkey came back on a url that is not an expected return page")
            delegate?.onError?(data: "Failed to start authentication process")
            return
        }
        passRedirectionDataToSDK(rediectionUrl: redirectionUrl)
    }

    /// Whether a url can end an authentication: an https url on Tap's domain, or on the host of the
    /// return url the card form announced for this very authentication
    /// - Parameter url: Where the authentication ended
    internal func isAllowedAuthenticationReturn(_ url:URL?) -> Bool {
        guard let url = url, url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        if TapCardView.isTapURL(url) { return true }
        if let announced:String = lastCardRedirection?.redirectUrl,
           let announcedHost:String = URL(string: announced)?.host?.lowercased() {
            return host == announcedHost
        }
        return false
    }

    /// The payer closed the browser before finishing, the same as backing out of the 3ds page
    func threeDSPasskeySessionDidCancel(_ session: ThreeDSPasskeySession) {
        threeDSPasskeySession = nil
        handleCardAuthenticationCanceled()
    }

    /// The process could not be completed, treat it the same as a failed start
    func threeDSPasskeySession(_ session: ThreeDSPasskeySession, didFailWith error: Error) {
        tapLog("TapCard: the passkey failed, \(error.localizedDescription)")
        threeDSPasskeySession = nil
        delegate?.onError?(data: "Failed to start authentication process")
    }
}
