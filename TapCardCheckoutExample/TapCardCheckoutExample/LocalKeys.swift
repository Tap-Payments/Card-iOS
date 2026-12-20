//
//  LocalKeys.swift
//  TapCardCheckoutExample
//
//  Your own sandbox keys, kept out of the repo. Debug builds read keys.local.json from the repo
//  root (it is gitignored), and Options > Saved key switches between them. See
//  keys.local.example.json for the format. The same file as Checkout-IOS uses.
//
//  A simulator reads the file straight off the Mac. A real device can't, so the "Copy local keys
//  (Debug)" build phase puts a copy inside the Debug app. Release builds carry nothing.
//

import Foundation

struct LocalKey: Decodable {
    let name: String
    let publicKey: String
    let merchantId: String?
}

enum LocalKeys {
    /// Read each time so edits to the file show up the next time Options opens.
    static var all: [LocalKey] {
        #if DEBUG
        #if targetEnvironment(simulator)
        // A simulator app can read files on the Mac; this file is TapCardCheckoutExample/TapCardCheckoutExample/LocalKeys.swift.
        let url:URL? = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("keys.local.json")
        #else
        // A device gets the copy the build phase put in the app
        let url:URL? = Bundle.main.url(forResource: "keys.local", withExtension: "json")
        #endif
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([LocalKey].self, from: data)) ?? []
        #else
        return []
        #endif
    }
}
