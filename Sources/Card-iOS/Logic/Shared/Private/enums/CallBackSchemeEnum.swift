//
//  CallBackSchemeEnum.swift
//  Card-iOS
//

import Foundation

/// An enum with all possible values expected as callbacks from the card web sdk
internal enum CallBackSchemeEnum:String {
    /// Will be called only when the card form is rendered
    case onReady
    /// The customer focused one of the card fields
    case onFocus
    /// The card form identified the brand of the typed card
    case onBinIdentification
    /// The validity of the typed card data changed
    case onInvalidInput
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
    /// The customer switched the save card toggle
    case onChangeSaveCardLater
    /// The card form resized itself and wants the native view to follow
    case onHeightChange

    /// The scheme the page the config api answers with fires its events on
    internal static let webSdkScheme:String = "tapButtonSDK://"
    /// The scheme the card form inside that page fires its own events on
    internal static let cardWebSdkScheme:String = "tapCardWebSDK://"
}
