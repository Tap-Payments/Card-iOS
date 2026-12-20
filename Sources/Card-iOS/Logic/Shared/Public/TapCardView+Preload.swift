//
//  TapCardView+Preload.swift
//  Card-iOS
//
//  Loads the card form before the screen that shows it exists, so it is ready the moment the
//  payer gets there. Asking the config api for the form and loading the page takes seconds; a
//  preload spends them while the payer is still on an earlier screen.
//
//  The same rules as Card-Flutter's `TapCardSDK.preload`, which runs on this sdk:
//  - A preload is used by the next `initTapCardSDK` whose configuration, card number, card expiry
//    and `disableCopyAndCut` are all equal to the preload's. Anything else loads as usual.
//  - A preloaded form is used once. Preload again for the next payment.
//  - Events the form fired while it waited (onReady, the card it was pre-filled with) reach the
//    delegate as soon as the form is shown.
//

import UIKit

@objc public extension TapCardView {

    /// Starts loading a card form ahead of time, for the next card view that asks for the same
    /// configuration. Call it as early as you can, ex on the screen before payment, and again
    /// whenever the configuration changes (the amount is part of it).
    ///
    /// Then call `initTapCardSDK` as usual on the payment screen, with equal values: the card view
    /// shows the preloaded form instead of loading one. With other values it loads its own and the
    /// preload is dropped.
    /// - Parameter configDict: The configuration, exactly as you will pass it to `initTapCardSDK`
    /// - Parameter cardNumber: The card number you will pre-fill, if any
    /// - Parameter cardExpiry: The card expiry you will pre-fill, if any
    /// - Parameter disableCopyAndCut: The value the card view will have, true unless you change it
    @objc static func preload(configDict: [String: Any], cardNumber: String = "", cardExpiry: String = "", disableCopyAndCut: Bool = true) {
        DispatchQueue.main.async {
            TapCardPreload.start(.init(configDict: configDict, cardNumber: cardNumber,
                                       cardExpiry: cardExpiry, disableCopyAndCut: disableCopyAndCut))
        }
    }

    /// Drops a preload that has not been used, ex when the payer leaves without paying
    @objc static func cancelPreload() {
        DispatchQueue.main.async { TapCardPreload.drop() }
    }
}

/// What a preload was started with. A card view only takes a preload asked for with equal values
internal struct TapCardPreloadRequest {
    let configDict: [String: Any]
    let cardNumber: String
    let cardExpiry: String
    let disableCopyAndCut: Bool

    func matches(_ other: TapCardPreloadRequest) -> Bool {
        return NSDictionary(dictionary: configDict).isEqual(to: other.configDict)
            && cardNumber == other.cardNumber
            && cardExpiry == other.cardExpiry
            && disableCopyAndCut == other.disableCopyAndCut
    }
}

/// The one form loading ahead of time, and the relay between it and whoever ends up showing it
internal final class TapCardPreload: NSObject, TapCardViewDelegate {

    /// The preload waiting for a card view, nil when there is none
    private(set) static var current: TapCardPreload?

    let request: TapCardPreloadRequest
    /// The card view doing the loading. Shown inside the card view that claims it
    let card: TapCardView
    /// Keeps the card in the window, out of sight: a web view outside any window does not render,
    /// so the form would never finish loading
    private var offscreenHost: UIView?
    /// The card view showing this form, once claimed
    private weak var owner: TapCardView?
    /// Events fired before the form was shown, replayed to the owner's delegate when it is
    private var buffered: [(TapCardViewDelegate) -> Void] = []
    /// The last height the form asked for, applied to the owner when it takes the form
    private var lastHeight: Double?
    /// Set when the form failed before anyone asked for it. A failed preload is never handed over,
    /// the card view loads its own instead, which may well succeed
    private(set) var failed = false

    private init(request: TapCardPreloadRequest) {
        self.request = request
        self.card = TapCardView(frame: .zero)
        super.init()
    }

    // MARK: - Lifecycle

    static func start(_ request: TapCardPreloadRequest) {
        drop()
        let preload = TapCardPreload(request: request)
        let window = keyWindow()
        if let window = window {
            let host = UIView(frame: CGRect(x: window.bounds.width + 100, y: 0, width: window.bounds.width, height: 400))
            host.isUserInteractionEnabled = false
            host.clipsToBounds = true
            window.addSubview(host)
            host.addSubview(preload.card)
            preload.card.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                preload.card.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                preload.card.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                preload.card.topAnchor.constraint(equalTo: host.topAnchor),
            ])
            preload.offscreenHost = host
        }
        preload.card.disableCopyAndCut = request.disableCopyAndCut
        preload.card.initTapCardSDK(configDict: request.configDict, delegate: preload,
                                    presentScannerIn: window?.rootViewController,
                                    cardNumber: request.cardNumber, cardExpiry: request.cardExpiry)
        // Only now, or the preload's own card view would take its own form in initTapCardSDK
        current = preload
    }

    /// Forgets the waiting preload, if any. Its form is taken down
    static func drop() {
        guard let preload = current else { return }
        current = nil
        preload.card.teardown()
        preload.card.removeFromSuperview()
        preload.offscreenHost?.removeFromSuperview()
        preload.offscreenHost = nil
        preload.buffered = []
    }

    /// Hands the waiting preload to a card view asking with equal values.
    /// - Returns: The preload, or nil when there is none that fits. A preload that does not fit is
    /// dropped, the card view's own values win
    static func claim(by owner: TapCardView, with request: TapCardPreloadRequest) -> TapCardPreload? {
        guard let preload = current else { return nil }
        guard !preload.failed, preload.request.matches(request) else {
            drop()
            return nil
        }
        current = nil
        preload.owner = owner
        preload.offscreenHost?.removeFromSuperview()
        preload.offscreenHost = nil
        return preload
    }

    /// Replays what the form said while it waited, now that the owner shows it
    func replay() {
        guard let owner = owner else { return }
        if let height = lastHeight {
            owner.changeHeight(to: height)
        }
        let events = buffered
        buffered = []
        if let delegate = owner.delegate {
            events.forEach { $0(delegate) }
        }
    }

    private static func keyWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        return windows.first(where: { $0.isKeyWindow }) ?? windows.first
    }

    // MARK: - Relaying the form's events

    /// Sends an event to the owner's delegate, or keeps it until there is an owner
    private func relay(_ event: @escaping (TapCardViewDelegate) -> Void) {
        if let owner = owner {
            if let delegate = owner.delegate { event(delegate) }
        } else {
            buffered.append(event)
        }
    }

    func onReady() { relay { $0.onReady?() } }
    func onFocus() { relay { $0.onFocus?() } }
    func onBinIdentification(data: String) { relay { $0.onBinIdentification?(data: data) } }
    func onInvalidInput(invalid: Bool) { relay { $0.onInvalidInput?(invalid: invalid) } }
    func onSuccess(data: String) { relay { $0.onSuccess?(data: data) } }
    func onError(data: String) {
        if owner == nil { failed = true }
        relay { $0.onError?(data: data) }
    }
    func onCanceled() { relay { $0.onCanceled?() } }
    func onScannerClick() { relay { $0.onScannerClick?() } }
    func onThreeDSRedirect(data: String) { relay { $0.onThreeDSRedirect?(data: data) } }
    func onChangeSaveCard(enabled: Bool) { relay { $0.onChangeSaveCard?(enabled: enabled) } }
    func onHeightChange(height: Double) {
        // The owner follows the form's height, and tells its own delegate
        if let owner = owner {
            owner.changeHeight(to: height)
        } else {
            lastHeight = height
        }
    }
}

// MARK: - Showing a preloaded form

internal extension TapCardView {

    /// Shows a preloaded form inside this card view, when one was started with these values.
    /// - Returns: True when the preloaded form is shown and nothing else has to load
    func showPreloadedForm(configDict: [String: Any], cardNumber: String, cardExpiry: String) -> Bool {
        let request = TapCardPreloadRequest(configDict: configDict, cardNumber: cardNumber,
                                            cardExpiry: cardExpiry, disableCopyAndCut: disableCopyAndCut)
        guard let preload = TapCardPreload.claim(by: self, with: request) else { return false }

        // This view's own web view stays empty and out of sight, the preloaded card covers it
        webView?.isHidden = true
        let card = preload.card
        card.removeFromSuperview()
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
        ])
        card.presentScannerIn = presentScannerIn
        embeddedPreload = preload
        DispatchQueue.main.async { preload.replay() }
        return true
    }

    /// Lets go of a preloaded form shown in this view, ex before loading another configuration
    func releasePreloadedForm() {
        guard let preload = embeddedPreload else { return }
        embeddedPreload = nil
        preload.card.teardown()
        preload.card.removeFromSuperview()
        webView?.isHidden = false
    }
}
