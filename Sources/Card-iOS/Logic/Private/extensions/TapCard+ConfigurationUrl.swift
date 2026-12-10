//
//  TapCard+ConfigurationUrl.swift
//  TapCardCheckOutKit
//
//  Created by Osama Rabie on 13/09/2023.
//

import Foundation
import SharedDataModels_iOS

internal extension TapCardView {
    
    /// The card form url comes from the config api and no longer carries the configurations, so they are
    /// read from the dictionary sent to the api instead. Keys are matched case insensitively, the same as
    /// when the configurations were read back out of the url
    /// - Parameter section: The top level key, ex `interface`
    /// - Parameter key: The key inside it, ex `locale`
    /// - Returns: The lowercased value, or nil when it was not passed
    private func configurationValue(in section:String, for key:String) -> String? {
        guard let configurations:[String:Any] = currentlyLoadedConfigDict,
              let sectionDictionary:[String:Any] = configurations.first(where: { $0.key.lowercased() == section.lowercased() })?.value as? [String:Any],
              let value:String = sectionDictionary.first(where: { $0.key.lowercased() == key.lowercased() })?.value as? String else {
            return nil
        }
        return value.lowercased()
    }
    
    /// Fetch the localisation selected by the parent app for the card sdk
    func getCardLocale() -> String {
        return configurationValue(in: "interface", for: "locale") ?? "en"
    }
    
    
    /// Fetch the theme selected by the parent app for the card sdk
    func getCardTheme() -> String {
        return configurationValue(in: "interface", for: "theme") ?? "light"
    }
    
    
    /// Fetch the edges selected by the parent app for the card sdk
    func getCardEdges() -> String {
        return configurationValue(in: "interface", for: "edges") ?? "curved"
    }
    
    
    /// Fetch the public key passed by the parent app for the card sdk
    func getCardKey() -> String {
        return configurationValue(in: "operator", for: "publicKey") ?? "pk_test_YhUjg9PNT8oDlKJ1aE2fMRz7"
    }
}
