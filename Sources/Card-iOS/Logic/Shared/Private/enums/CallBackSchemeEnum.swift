//
//  CallBackSchemeEnum.swift
//  Card-iOS
//

import Foundation

/// An enum with all possible values expected as callbacks from the card web sdk
internal enum CallBackSchemeEnum:String, CaseIterable {
    /// Will be called only when the card form is rendered
    case onReady
    /// The customer focused one of the card fields
    case onFocus
    /// The card form identified the brand of the typed card
    case onBinIdentification
    /// The typed card data became invalid
    case onInvalidInput
    /// The typed card data became valid
    case onValidInput
    /// An error happened with the card form or its apis
    case onError
    /// The token has been generated
    case onSuccess
    /// The customer canceled from inside the page
    case onCancel
    /// The card form needs a 3ds page to be displayed to authenticate the customer
    case on3dsRedirect
    /// A passkey authentication finished and the return page is handing the answer back
    case onPasskeyRedirect
    /// The customer asked to scan a card
    case onScannerClick
    /// The customer tapped the NFC button. Never shown on iOS, NFC is always turned off
    case onNfcClick
    /// The customer switched the save card toggle
    case onChangeSaveCardLater
    /// The card form resized itself and wants the native view to follow
    case onHeightChange

    /// The scheme the card form fires its events on
    internal static let cardWebSdkScheme:String = "tapCardWebSDK://"

    /// The event a card form url names, read from the url's host and matched whole, ignoring case
    /// - Parameter url: ex `tapCardWebSDK://onSuccess?data=...`
    /// - Returns: The event, or nil when the host is not one of them
    internal static func event(from url:URL) -> CallBackSchemeEnum? {
        guard let host:String = url.host?.lowercased() else { return nil }
        return allCases.first { $0.rawValue.lowercased() == host }
    }
}
