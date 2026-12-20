//
//  LocalKeys.swift
//  TapCardCheckoutExample
//
//  Your own sandbox keys and test cards, kept out of the repo. Debug builds read keys.local.json
//  from the repo root (it is gitignored): Options > Saved key switches between the keys, and
//  Options > Test card lists the cards before the public ones. See keys.local.example.json for the
//  format. A file that is only a list of keys, as Checkout-IOS uses, still works.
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

/// A card that only works in your sandbox, such as a passkey card, kept out of the public repo
struct LocalTestCard: Decodable {
    let label: String
    let number: String
    /// `MM/YY`, or nil to use the expiry row
    let expiry: String?
}

/// keys.local.json is either a list of keys, or `{ "keys": [...], "testCards": [...] }`
private struct LocalFile: Decodable {
    var keys: [LocalKey] = []
    var testCards: [LocalTestCard] = []

    init(from decoder: Decoder) throws {
        if let keys = try? decoder.singleValueContainer().decode([LocalKey].self) {
            self.keys = keys
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keys = try container.decodeIfPresent([LocalKey].self, forKey: .keys) ?? []
        testCards = try container.decodeIfPresent([LocalTestCard].self, forKey: .testCards) ?? []
    }

    private enum CodingKeys: String, CodingKey { case keys, testCards }
}

enum LocalKeys {
    /// Read each time so edits to the file show up the next time Options opens.
    static var all: [LocalKey] { file?.keys ?? [] }

    /// The test cards from keys.local.json, none when it has none
    static var testCards: [LocalTestCard] { file?.testCards ?? [] }

    private static var file: LocalFile? {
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
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LocalFile.self, from: data)
        #else
        return nil
        #endif
    }
}
