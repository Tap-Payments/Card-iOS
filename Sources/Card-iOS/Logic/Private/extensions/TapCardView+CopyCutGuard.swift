//
//  TapCardView+CopyCutGuard.swift
//  Card-iOS
//

import WebKit

extension TapCardView {
    /// Cancels the `copy` and `cut` events, which the text selection menu's Copy and Cut and the
    /// keyboard shortcuts fire. WebKit then puts nothing from the field on the pasteboard, and Cut
    /// leaves the text in place. Pasting is left alone.
    static let copyCutGuardScript = """
    (function () {
      function block(e) { e.preventDefault(); e.stopImmediatePropagation(); }
      window.addEventListener('copy', block, true);
      window.addEventListener('cut', block, true);
    })();
    """

    /// Gives the web view the user scripts the view's options ask for. They run from the next load
    /// of the card form.
    internal func installUserScripts() {
        guard let userContentController = webView?.configuration.userContentController else { return }
        // TapCardView adds no other user scripts, so it can start again from none.
        userContentController.removeAllUserScripts()
        if disableCopyAndCut {
            // In every frame, so it covers the card fields' iframe, and at the start of every
            // document, so an iframe that reloads (for example on a theme change) gets it again.
            // In its own content world, so the page's scripts can't see or change it.
            userContentController.addUserScript(WKUserScript(source: TapCardView.copyCutGuardScript,
                                                             injectionTime: .atDocumentStart,
                                                             forMainFrameOnly: false,
                                                             in: .defaultClient))
        }
    }
}
