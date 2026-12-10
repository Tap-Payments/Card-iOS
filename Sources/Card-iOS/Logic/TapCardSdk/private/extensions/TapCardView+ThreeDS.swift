//
//  TapCardView+ThreeDS.swift
//  Card-iOS
//
//  The 3ds page the card form asks for, and handing its result back to the form.
//

import Foundation
import UIKit
import WebKit
import SwiftEntryKit
import SharedDataModels_iOS

/// Runs the authentications the card form asks for
extension TapCardView {

    /// Will handle & starte the redirection process when called
    /// - Parameter data: The data string fetched from the url parameter
    internal func handleRedirection(data:String) {
        // let us make sure we have the data we need to start such a process
        guard let cardRedirection:CardRedirection = try? CardRedirection(data),
              let _:String = cardRedirection.threeDsUrl,
              let _:String = cardRedirection.redirectUrl else {
            // This means, there is such an error from the integration with web sdk
            delegate?.onError?(data: "Failed to start authentication process")
            return
        }
        
        // This means we are ok to start the authentication process
        let threeDsView:ThreeDSView = .init(frame: .zero)
        // Set to web view the needed urls
        threeDsView.cardRedirectionData = cardRedirection
        // Set the selected card locale for correct semantic rendering
        threeDsView.selectedLocale = getCardLocale()
        // Set to web view what should it when the process is canceled by the user
        threeDsView.threeDSCanceled = {
            // dismiss the threeds page, then tell the merchant and the card form
            SwiftEntryKit.dismiss {
                DispatchQueue.main.async {
                    self.handleCardAuthenticationCanceled()
                }
            }
        }
        // Hide or show the powered by tap based on coming parameter
        threeDsView.poweredByTapView.isHidden = !(cardRedirection.powered ?? true)
        // Set to web view what should it when the process is completed by the user
        threeDsView.redirectionReached = { redirectionUrl in
            SwiftEntryKit.dismiss {
                DispatchQueue.main.async {
                    self.passRedirectionDataToSDK(rediectionUrl: redirectionUrl)
                }
            }
        }
        // Set to web view what should it do when the content is loaded in the background
        threeDsView.idleForWhile = {
            DispatchQueue.main.async {
                SwiftEntryKit.display(entry: threeDsView, using: threeDsView.swiftEntryAttributes())
            }
        }
        // Tell it to start rendering 3ds content in background
        threeDsView.startLoading()
        
    }
    
    /// Tells the web sdk the process is finished with the data from backend
    /// - Parameter rediectionUrl: The url with the needed data coming from back end at the end of the currently running process
    internal func passRedirectionDataToSDK(rediectionUrl:String) {
        webView?.evaluateJavaScript("window.loadAuthentication('\(rediectionUrl)')")
        //generateTapToken()
    }

    /// The payer backed out of the 3ds page. The merchant gets `onCanceled`, and the `onError` with the
    /// same text as before, as merchants already read that one to spot a cancel. The card form is asked
    /// to drop the pending authentication instead of being reloaded, so what the payer typed stays
    internal func handleCardAuthenticationCanceled() {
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
}
