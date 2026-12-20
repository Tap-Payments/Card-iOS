//
//  CardFlowSelfTest.swift
//  TapCardCheckoutExample
//
//  Runs the card form through every configuration value and flow it supports, one case at a time,
//  and reports what happened. Start the app with the `-cardSelfTest` launch argument; debug builds
//  only. Each result is printed as one `SELFTEST {json}` line, then `SELFTEST-DONE`.
//
//  It needs a sandbox key in keys.local.json (the first entry is used) for the environment the
//  sdk talks to.
//

import UIKit
import Card_iOS

#if DEBUG

/// What a case passes on
enum SelfTestExpectation {
    /// The form loads and fires onReady, with no onError
    case ready
    /// onError fires (before or after onReady)
    case error
    /// The card is tokenized: onSuccess with an id starting with this prefix
    case success(idPrefix: String)
    /// A 3ds page is asked for: onThreeDSRedirect
    case threeDS
    /// Only recorded, there is no fixed right answer
    case observe

    var label: String {
        switch self {
        case .ready: return "onReady"
        case .error: return "onError"
        case .success(let prefix): return "onSuccess \(prefix)…"
        case .threeDS: return "onThreeDSRedirect"
        case .observe: return "observe"
        }
    }
}

/// One run of the card form
struct SelfTestCase {
    let group: String
    let name: String
    /// Changes made to the base configuration
    let change: (inout [String: Any]) -> Void
    /// A card to pre-fill and tokenize, nil to only load the form
    var card: (number: String, expiry: String)? = nil
    let expect: SelfTestExpectation
    /// Preloads this configuration first (or `preloadOther`'s), waits, then shows the card
    var preload: PreloadMode = .none
}

enum PreloadMode {
    case none
    /// TapCardView.preload with the same configuration, 10 seconds before the card view asks
    case same
    /// A preload with another amount: the card view must not use it
    case other
}

final class CardFlowSelfTestViewController: UIViewController {

    private var cases: [SelfTestCase] = []
    private var index = 0
    private var cardView: TapCardView?
    private var listener: SelfTestListener?
    private var events: [String] = []
    private var startedAt = Date()
    private var finished = false
    private var tokenAsked = false
    private var timeout: DispatchWorkItem?
    private var results: [[String: Any]] = []
    private let log = UITextView()
    private let cardHost = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "Card self-test"
        cardHost.translatesAutoresizingMaskIntoConstraints = false
        log.translatesAutoresizingMaskIntoConstraints = false
        log.isEditable = false
        log.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        view.addSubview(cardHost)
        view.addSubview(log)
        NSLayoutConstraint.activate([
            cardHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            cardHost.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            cardHost.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            cardHost.heightAnchor.constraint(equalToConstant: 260),
            log.topAnchor.constraint(equalTo: cardHost.bottomAnchor, constant: 8),
            log.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            log.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            log.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        cases = CardFlowSelfTestViewController.allCases()
        // -cardSelfTestOnly <text> runs only the cases whose name contains the text
        let arguments = ProcessInfo.processInfo.arguments
        if let at = arguments.firstIndex(of: "-cardSelfTestOnly"), at + 1 < arguments.count {
            let filter = arguments[at + 1].lowercased()
            cases = cases.filter { $0.name.lowercased().contains(filter) || $0.group.lowercased().contains(filter) }
        }
        append("Running \(cases.count) cases with key \"\(LocalKeys.all.first?.name ?? "none")\"")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.runNext() }
    }

    // MARK: - Base configuration

    /// The same shape as the example's own configuration, with the first saved key
    static func baseConfiguration() -> [String: Any] {
        let key = LocalKeys.all.first
        var config: [String: Any] = [
            "operator": ["publicKey": key?.publicKey ?? "REPLACE_WITH_YOUR_KEY"],
            "scope": "Token",
            "purpose": "CHARGE",
            "order": ["id": "", "amount": 1, "currency": "SAR", "description": "Self-test", "reference": "order_ref"],
            "customer": ["id": "",
                         "name": [["lang": "en", "first": "TAP", "middle": "", "last": "PAYMENTS"]],
                         "nameOnCard": "TAP PAYMENTS",
                         "editable": true,
                         "contact": ["email": "tap@tap.company",
                                     "phone": ["countryCode": "+965", "number": "88888888"]]],
            "features": ["alternativeCardInputs": ["cardScanner": true],
                         "acceptanceBadge": true,
                         "customerCards": ["saveCard": true, "autoSaveCard": false]],
            "acceptance": ["supportedSchemes": ["AMEX", "VISA", "MASTERCARD", "OMANNET", "MADA"],
                           "supportedFundSource": ["CREDIT", "DEBIT"],
                           "supportedPaymentAuthentications": ["3DS"]],
            "fieldVisibility": ["card": ["cvv": false, "cardHolder": true]],
            "interface": ["locale": "en", "theme": "light", "edges": "curved", "cardDirection": "ltr",
                          "powered": true, "loader": true, "colorStyle": "colored"],
        ]
        if let merchantId = key?.merchantId, !merchantId.isEmpty {
            config["merchant"] = ["id": merchantId]
        }
        return config
    }

    /// Sets a value at a path, creating the dictionaries on the way
    static func set(_ config: inout [String: Any], _ path: [String], _ value: Any?) {
        guard let first = path.first else { return }
        if path.count == 1 {
            config[first] = value
            return
        }
        var child = config[first] as? [String: Any] ?? [:]
        set(&child, Array(path.dropFirst()), value)
        config[first] = child
    }

    // MARK: - Cases

    static func allCases() -> [SelfTestCase] {
        var all: [SelfTestCase] = []
        func load(_ group: String, _ name: String, expect: SelfTestExpectation = .ready, _ change: @escaping (inout [String: Any]) -> Void) {
            all.append(.init(group: group, name: name, change: change, expect: expect))
        }
        func value(_ group: String, _ path: [String], _ values: [Any], expect: SelfTestExpectation = .ready) {
            for v in values {
                load(group, "\(path.joined(separator: ".")) = \(v)", expect: expect) { set(&$0, path, v) }
            }
        }

        // Preload: how long until onReady, cold and preloaded
        all.append(.init(group: "preload", name: "timing: cold load", change: { _ in }, expect: .ready))
        all.append(.init(group: "preload", name: "timing: preloaded 10s before", change: { _ in }, expect: .ready, preload: .same))
        all.append(.init(group: "preload", name: "preload with another amount is not used", change: { _ in }, expect: .ready, preload: .other))
        all.append(.init(group: "preload", name: "preloaded, then tokenized", change: { _ in },
                         card: ("4242424242424242", "01/39"), expect: .success(idPrefix: "tok_"), preload: .same))

        // Loading the form
        load("Load", "full configuration") { _ in }
        load("Load", "minimal: operator + order only") { config in
            let op = config["operator"]
            config = ["operator": op as Any, "order": ["amount": 1, "currency": "SAR"]]
        }
        load("Load", "no merchant id") { set(&$0, ["merchant"], nil) }
        load("Load", "merchant.id = empty string") { set(&$0, ["merchant"], ["id": ""]) }
        load("Load", "minimal: operator + order + merchant.id empty") { config in
            let op = config["operator"]
            config = ["operator": op as Any, "merchant": ["id": ""], "order": ["amount": 1, "currency": "SAR"]]
        }

        // interface
        value("interface", ["interface", "locale"], ["en", "ar", "dynamic"])
        value("interface", ["interface", "theme"], ["light", "dark", "dynamic"])
        value("interface", ["interface", "edges"], ["straight", "curved", "circular"])
        value("interface", ["interface", "cardDirection"], ["ltr", "rtl", "dynamic"])
        value("interface", ["interface", "colorStyle"], ["colored", "monochrome"])
        value("interface", ["interface", "loader"], [true, false])
        value("interface", ["interface", "powered"], [true])
        value("interface", ["interface", "powered"], [false], expect: .observe)

        // acceptance
        for scheme in ["AMEX", "BENEFIT", "MADA", "MASTERCARD", "MEEZA", "OMANNET", "VISA"] {
            load("acceptance", "supportedSchemes = [\(scheme)]") { set(&$0, ["acceptance", "supportedSchemes"], [scheme]) }
        }
        value("acceptance", ["acceptance", "supportedFundSource"], [["CREDIT"], ["DEBIT"]])
        value("acceptance", ["acceptance", "supportedRegions"], [["LOCAL"], ["REGIONAL"], ["GLOBAL"]])
        value("acceptance", ["acceptance", "supportedCountries"], [["KW"], ["SA", "AE"]])
        for type in ["CARD", "DEVICE_WALLET", "EXPRESS_CHECKOUT_WALLET", "PASS_THRU_WALLET", "STORED_VALUE_WALLET", "CASH_WALLET", "BNPL"] {
            load("acceptance", "supportedPaymentTypes = [\(type)]") { set(&$0, ["acceptance", "supportedPaymentTypes"], [type]) }
        }

        // fieldVisibility
        value("fieldVisibility", ["fieldVisibility", "card", "cardHolder"], [true, false])
        value("fieldVisibility", ["fieldVisibility", "card", "cvv"], [true, false])
        value("fieldVisibility", ["fieldVisibility", "card", "savedCardCVV"], [true, false])

        // features
        value("features", ["features", "acceptanceBadge"], [true, false])
        value("features", ["features", "alternativeCardInputs", "cardScanner"], [true, false])
        value("features", ["features", "customerCards", "saveCard"], [true, false])
        value("features", ["features", "customerCards", "autoSaveCard"], [true, false])

        // order
        for currency in ["AED", "BHD", "EGP", "EUR", "GBP", "KWD", "OMR", "QAR", "SAR", "USD"] {
            load("order", "currency = \(currency)") { set(&$0, ["order", "currency"], currency) }
        }
        load("order", "metadata = {key: value}") { set(&$0, ["order", "metadata"], ["key": "value"]) }

        // customer
        value("customer", ["customer", "name"], [[["lang": "ar", "first": "تاب", "last": "للدفع"]],
                                                [["lang": "dynamic", "first": "TAP", "last": "PAYMENTS"]]])
        value("customer", ["customer", "editable"], [true, false])
        load("customer", "contact = email only") { set(&$0, ["customer", "contact"], ["email": "tap@tap.company"]) }
        load("customer", "contact = phone only") { set(&$0, ["customer", "contact"], ["phone": ["countryCode": "+965", "number": "88888888"]]) }

        // transaction, invoice, post, redirect
        load("transaction", "every transaction field") { config in
            set(&config, ["transaction"], ["id": "", "mode": "", "reference": "trx_ref", "metadata": ["key": "value"],
                                           "cardHolderLogin": ["type": "", "timestamp": ""], "intent": ["id": ""],
                                           "paymentAgreement": ["id": "", "contract": ["id": ""]]])
        }
        load("invoice", "invoice.id = inv") { set(&$0, ["invoice", "id"], "inv") }
        load("post", "post.url = https://example.com/webhook") { set(&$0, ["post", "url"], "https://example.com/webhook") }
        load("redirect", "redirect.url = https://example.com/done") { set(&$0, ["redirect", "url"], "https://example.com/done") }

        // Errors the merchant can cause
        load("errors", "unknown public key", expect: .error) { set(&$0, ["operator", "publicKey"], "pk_test_doesNotExist0000000000") }
        load("errors", "empty public key", expect: .error) { set(&$0, ["operator", "publicKey"], "") }
        load("errors", "no order", expect: .observe) { set(&$0, ["order"], nil) }
        load("errors", "unknown currency XXX", expect: .observe) { set(&$0, ["order", "currency"], "XXX") }

        // Tokenizing
        let visa = (number: "4242424242424242", expiry: "01/39")
        let mastercard = (number: "5123450000000008", expiry: "01/39")
        for purpose in ["CHARGE", "AUTHORIZE", "SAVE_TOKEN", "SAVE_AUTHENTICATED_TOKEN"] {
            all.append(.init(group: "token", name: "scope Token, purpose \(purpose), 4242",
                             change: { set(&$0, ["purpose"], purpose) }, card: visa, expect: .success(idPrefix: "tok_")))
        }
        all.append(.init(group: "token", name: "scope Token, Mastercard 5123", change: { _ in }, card: mastercard, expect: .success(idPrefix: "tok_")))
        all.append(.init(group: "token", name: "scope AuthenticatedToken, 4242 (no 3ds)",
                         change: { set(&$0, ["scope"], "AuthenticatedToken") }, card: visa, expect: .success(idPrefix: "auth_")))
        all.append(.init(group: "token", name: "scope AuthenticatedToken, 5123 (frictionless 3ds)",
                         change: { set(&$0, ["scope"], "AuthenticatedToken") }, card: mastercard, expect: .success(idPrefix: "auth_")))
        // Your own cards from keys.local.json, such as passkey cards. Named by position only, so
        // the results can be shared without the card numbers
        for (index, card) in LocalKeys.testCards.enumerated() {
            all.append(.init(group: "token", name: "local test card \(index + 1) (keys.local.json)",
                             change: { set(&$0, ["scope"], "AuthenticatedToken") },
                             card: (card.number, card.expiry ?? "01/39"), expect: .observe))
        }
        all.append(.init(group: "token", name: "incomplete card 4242424",
                         change: { _ in }, card: ("4242424", "01/39"), expect: .observe))

        // Last: a 3ds challenge stays on screen once it opens
        all.append(.init(group: "3ds", name: "scope AuthenticatedToken, 4508 challenge card",
                         change: { set(&$0, ["scope"], "AuthenticatedToken") }, card: ("4508750015741019", "01/39"), expect: .threeDS))
        return all
    }

    // MARK: - Running

    private func runNext() {
        cardView?.removeFromSuperview()
        cardView = nil
        guard index < cases.count else { return done() }
        let current = cases[index]
        events = []
        finished = false
        tokenAsked = false
        startedAt = Date()

        var config = CardFlowSelfTestViewController.baseConfiguration()
        current.change(&config)

        switch current.preload {
        case .none: break
        case .same, .other:
            var preloaded = config
            if case .other = current.preload { CardFlowSelfTestViewController.set(&preloaded, ["order", "amount"], 99) }
            TapCardView.preload(configDict: preloaded, cardNumber: current.card?.number ?? "", cardExpiry: current.card?.expiry ?? "")
            append("   preloading, then waiting 10s")
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.show(current, config: config) }
            return
        }
        show(current, config: config)
    }

    /// Puts a card view on screen for the case and starts its timer
    private func show(_ current: SelfTestCase, config: [String: Any]) {
        startedAt = Date()

        let card = TapCardView()
        card.translatesAutoresizingMaskIntoConstraints = false
        cardHost.addSubview(card)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: cardHost.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: cardHost.trailingAnchor),
            card.topAnchor.constraint(equalTo: cardHost.topAnchor),
        ])
        cardView = card
        // A listener per case, so a late callback from the last case's form is not counted here
        let caseIndex = index
        let listener = SelfTestListener { [weak self] event in
            guard let self, self.index == caseIndex else { return }
            self.handle(event)
        }
        self.listener = listener
        card.initTapCardSDK(configDict: config, delegate: listener, presentScannerIn: self,
                            cardNumber: current.card?.number ?? "", cardExpiry: current.card?.expiry ?? "")

        let limit: TimeInterval = current.card == nil ? 30 : 60
        let work = DispatchWorkItem { [weak self] in self?.finish(reason: "timeout after \(Int(limit))s") }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + limit, execute: work)
    }

    private func record(_ event: String) {
        let ms = Int(Date().timeIntervalSince(startedAt) * 1000)
        events.append("\(event) @\(ms)ms")
    }

    /// Decides once the events are enough to judge the case
    private func check() {
        guard !finished, index < cases.count else { return }
        let current = cases[index]
        let names = events.map { $0.components(separatedBy: " ").first ?? "" }
        switch current.expect {
        case .ready, .observe where current.card == nil:
            if names.contains("onError") { return finish(reason: nil) }
            // A late error would still show up, so wait a moment after the form is ready
            if names.contains("onReady") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.finish(reason: nil) }
            }
        case .error:
            if names.contains("onError") { finish(reason: nil) }
            else if names.contains("onReady") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.finish(reason: nil) }
            }
        default:
            if names.contains("onSuccess") || names.contains("onThreeDSRedirect") || names.contains("onError") {
                finish(reason: nil)
            }
        }
    }

    private func askForToken(after delay: TimeInterval) {
        guard !tokenAsked, !finished, cases[index].card != nil else { return }
        tokenAsked = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.finished else { return }
            self.record("generateTapToken()")
            self.cardView?.generateTapToken()
        }
    }

    private func finish(reason: String?) {
        guard !finished else { return }
        finished = true
        timeout?.cancel()
        let current = cases[index]
        let names = events.map { $0.components(separatedBy: " ").first ?? "" }

        var passed: Bool?
        switch current.expect {
        case .ready: passed = names.contains("onReady") && !names.contains("onError")
        case .error: passed = names.contains("onError")
        case .threeDS: passed = names.contains("onThreeDSRedirect")
        case .success(let prefix):
            passed = events.contains { $0.hasPrefix("onSuccess") && $0.contains("\"id\":\"\(prefix)") }
        case .observe: passed = nil
        }

        let result: [String: Any] = [
            "n": index + 1,
            "group": current.group,
            "case": current.name,
            "expected": current.expect.label,
            "result": passed.map { $0 ? "PASS" : "FAIL" } ?? "INFO",
            "note": reason ?? "",
            "events": events,
        ]
        results.append(result)
        if let data = try? JSONSerialization.data(withJSONObject: result), let line = String(data: data, encoding: .utf8) {
            FileHandle.standardError.write(Data("SELFTEST \(line)\n".utf8))
        }
        append("\(result["result"]!)  \(current.group) · \(current.name)")

        // The 3ds case leaves its page on screen, so it is always the last one
        index += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.runNext() }
    }

    private func done() {
        let pass = results.filter { ($0["result"] as? String) == "PASS" }.count
        let fail = results.filter { ($0["result"] as? String) == "FAIL" }.count
        let info = results.filter { ($0["result"] as? String) == "INFO" }.count
        append("Done: \(pass) passed, \(fail) failed, \(info) recorded only")
        FileHandle.standardError.write(Data("SELFTEST-DONE \(pass) passed, \(fail) failed, \(info) info\n".utf8))
    }

    private func append(_ line: String) {
        log.text = (log.text ?? "") + line + "\n"
        log.scrollRangeToVisible(NSRange(location: max(0, log.text.count - 1), length: 1))
    }

    /// Keeps a callback's data short in the report, with the token or error id first
    private func short(_ data: String) -> String {
        let flat = data.replacingOccurrences(of: "\n", with: " ")
        return flat.count > 400 ? String(flat.prefix(400)) + "…" : flat
    }

    // MARK: - Events

    private func handle(_ event: SelfTestListener.Event) {
        switch event {
        case .ready:
            record("onReady")
            // A card that never turns valid is still tried, to see what the form says
            if cases[index].card != nil { askForToken(after: 10) }
            check()
        case .focus: record("onFocus")
        case .bin(let brand): record("onBinIdentification \(brand)")
        case .invalid(let invalid):
            record("onInvalidInput \(invalid)")
            if !invalid { askForToken(after: 1) }
        case .saveCard(let on): record("onChangeSaveCard \(on)")
        case .scanner: record("onScannerClick")
        case .threeDS(let data): record("onThreeDSRedirect \(short(data))"); check()
        case .success(let data): record("onSuccess \(short(data))"); check()
        case .error(let data): record("onError \(short(data))"); check()
        case .canceled: record("onCanceled"); check()
        }
    }
}


/// Receives one case's callbacks and hands them to the runner
final class SelfTestListener: NSObject, TapCardViewDelegate {
    enum Event {
        case ready, focus, scanner, canceled
        case bin(String)
        case invalid(Bool)
        case saveCard(Bool)
        case threeDS(String), success(String), error(String)
    }
    private let send: (Event) -> Void
    init(_ send: @escaping (Event) -> Void) { self.send = send }

    func onReady() { send(.ready) }
    func onFocus() { send(.focus) }
    func onBinIdentification(data: String) {
        let brand = (try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any])?["card_brand"] as? String
        send(.bin(brand ?? "?"))
    }
    func onInvalidInput(invalid: Bool) { send(.invalid(invalid)) }
    func onChangeSaveCard(enabled: Bool) { send(.saveCard(enabled)) }
    func onScannerClick() { send(.scanner) }
    func onThreeDSRedirect(data: String) { send(.threeDS(data)) }
    func onSuccess(data: String) { send(.success(data)) }
    func onError(data: String) { send(.error(data)) }
    func onCanceled() { send(.canceled) }
}

#endif
