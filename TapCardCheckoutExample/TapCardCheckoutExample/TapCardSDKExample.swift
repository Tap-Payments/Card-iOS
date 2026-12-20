//
//  CardWebSDKExample.swift
//  TapCardCheckoutExample
//
//

import UIKit
import Card_iOS

class TapCardSDKExample: UIViewController {
    @IBOutlet weak var tapCardView: TapCardView!
    @IBOutlet weak var button: UIButton!
    @IBOutlet weak var eventsTextView: UITextView!
    
    
    
    var dictConfig:[String:Any] = TapCardSDKExample.defaultConfiguration()

    /// The configuration the example starts from, with the first key of keys.local.json when there is one
    static func defaultConfiguration() -> [String:Any] {
        var config:[String:Any] = ["operator":["publicKey":"REPLACE_WITH_YOUR_KEY"],
                                   "scope":"Token",
                                   "purpose":"CHARGE",
                                   "transaction":["paymentAgreement":["id":"",
                                                                      "contract":["id":""]],"reference":"trx_ref"],
                                   "order":["id":"",
                                            "amount":1,
                                            "currency":"SAR",
                                            "description": "Authentication description",
                                            "reference":"order_ref",
                                            "metadata":["key":"value"]],
                                   "invoice":["id":"inv"],
                                   "merchant":["id":"1124340"],
                                   "customer":["id":"",
                                               "name":[["lang":"en","first":"TAP","middle":"","last":"PAYMENTS"]],
                                               "nameOnCard":"TAP PAYMENTS",
                                               "editable":true,
                                               "contact":["email":"tap@tap.company",
                                                          "phone":["countryCode":"+965","number":"88888888"]]],
                                   "features":["alternativeCardInputs":["cardScanner":true],
                                               "acceptanceBadge":true,
                                               "customerCards":["saveCard":true,
                                                                "autoSaveCard":true]
                                               
                                   ],
                                   "acceptance":["supportedSchemes":["AMEX","VISA","MASTERCARD","OMANNET","MADA"],
                                                 "supportedFundSource":["CREDIT","DEBIT"],
                                                 "supportedPaymentAuthentications":["3DS"]],
                                   "fieldVisibility":["card":["cvv":false,
                                                     "cardHolder":true]],
                                   "interface":["locale": "dynamic",
                                                "theme": UIView().traitCollection.userInterfaceStyle == .dark ? "dark": "light",
                                                "edges": "curved",
                                                "cardDirection": "LTR",
                                                "powered":true,
                                                "loader": true,
                                                "colorStyle":UIView().traitCollection.userInterfaceStyle == .dark ? "monochrome": "colored"],
                                   "post":["url":""]]
        if let saved = LocalKeys.all.first {
            config["operator"] = ["publicKey": saved.publicKey]
            if let merchantId = saved.merchantId, !merchantId.isEmpty {
                config["merchant"] = ["id": merchantId]
            }
        }
        return config
    }
    
    /// Whether the card form last said its data is valid. Tapping Generate Token greys the button out,
    /// and a cancelled 3ds keeps the typed card, so no new validity event comes to turn it back on
    var isCardDataValid:Bool = false

    override func viewDidLoad() {
        super.viewDidLoad()
        #if DEBUG
        // Started with -cardSelfTest: run every card flow instead of the example screen
        if ProcessInfo.processInfo.arguments.contains("-cardSelfTest") || ProcessInfo.processInfo.arguments.contains("-cardSelfTestOnly") {
            DispatchQueue.main.async {
                self.navigationController?.pushViewController(CardFlowSelfTestViewController(), animated: false)
            }
            return
        }
        #endif
        // On a simulator, start with the first key of keys.local.json instead of the placeholder
        if let saved = LocalKeys.all.first,
           (dictConfig["operator"] as? [String:Any])?["publicKey"] as? String == "REPLACE_WITH_YOUR_KEY" {
            dictConfig["operator"] = ["publicKey": saved.publicKey]
            // The merchant the key belongs to
            if let merchantId = saved.merchantId, !merchantId.isEmpty {
                dictConfig["merchant"] = ["id": merchantId]
            }
        }
        setupTapCardSDK()
        button.isEnabled = false
        // Loads a second card form ahead of time, for Options > Preloaded card screen
        TapCardView.preload(configDict: dictConfig)
    do {
                    let jsonData = try JSONSerialization.data(withJSONObject: self.dictConfig, options: [.prettyPrinted])
                            print(String(data: jsonData, encoding: .utf8) ?? "")
                        } catch {
                            print("json serialization error: \(error)")
                        }
    }

    func setupTapCardSDK(cardNumber:String = "", cardExpiry:String = "") {
        tapCardView.initTapCardSDK(configDict: self.dictConfig, delegate: self, cardNumber: cardNumber, cardExpiry: cardExpiry)
    }
    
    @IBAction func generateToken(_ sender: Any) {
        button.isEnabled = false
        tapCardView?.generateTapToken()
    }
    
    @IBAction func optionsClicked(_ sender: Any) {
        let alertController:UIAlertController = .init(title: "Options", message: "Select one please", preferredStyle: .actionSheet)
        alertController.addAction(.init(title: "Copy logs", style: .default, handler: { _ in
            UIPasteboard.general.string = self.eventsTextView.text
        }))
        
        alertController.addAction(.init(title: "Clear logs", style: .default, handler: { _ in
            self.eventsTextView.text = ""
        }))
        
        alertController.addAction(.init(title: "Card config", style: .default, handler: { _ in
            self.configClicked()
        }))
        
        
        alertController.addAction(.init(title: "Preloaded card screen", style: .default, handler: { _ in
            let screen = PreloadedCardScreen(configuration: self.dictConfig)
            screen.onLeave = {
                // A preloaded form is used once: preload again for the next visit
                TapCardView.preload(configDict: self.dictConfig)
            }
            self.navigationController?.pushViewController(screen, animated: true)
        }))
        alertController.addAction(.init(title: "Cancel", style: .cancel))
        present(alertController, animated: true)
    }
    
    func configClicked() {
        let configCtrl:CardSettingsViewController = storyboard?.instantiateViewController(withIdentifier: "CardSettingsViewController") as! CardSettingsViewController
        configCtrl.config = dictConfig
        configCtrl.delegate = self
        //present(configCtrl, animated: true)
        self.navigationController?.pushViewController(configCtrl, animated: true)
        
    }
    
    /*func setConfig(config: CardWebSDKConfig) {
        self.config = config
    }*/
}


extension TapCardSDKExample: CardSettingsViewControllerDelegate {
    
    func updateConfig(config: [String:Any], cardNumber:String, cardExpiry:String) {
        self.dictConfig = config
        
        setupTapCardSDK(cardNumber: cardNumber, cardExpiry: cardExpiry)
        // The configuration changed, so the form preloaded for it no longer fits
        TapCardView.preload(configDict: config)
    }
    
}

extension TapCardSDKExample: TapCardViewDelegate {
    func onHeightChange(height: Double) {
        //print("CardWebSDKExample onHeightChange \(height)")
    }
    
    func onBinIdentification(data: String) {
        //print("CardWebSDKExample onBinIdentification \(data)")
        eventsTextView.text = "\n\n========\n\nonBinIdentification \(data)\(eventsTextView.text ?? "")"
    }
    
    func onValidInput(valid: Bool) {
        print("CardWebSDKExample onValidInput \(valid)")

    }
    
    func onInvalidInput(invalid: Bool) {
        //print("CardWebSDKExample onInvalidInput \(invalid)")
        eventsTextView.text = "\n\n========\n\nonInvalidInput \(invalid)\(eventsTextView.text ?? "")"
        isCardDataValid = !invalid
        button.isEnabled = !invalid
    }
    
    
    func onChangeSaveCard(enabled: Bool) {
        //print("CardWebSDKExample onInvalidInput \(invalid)")
        eventsTextView.text = "\n\n========\n\nonChangeSaveCard \(enabled)\(eventsTextView.text ?? "")"
    }
    
    func onSuccess(data: String) {
        //print("CardWebSDKExample onSuccess \(data)")
        eventsTextView.text = "\n\n========\n\nonSuccess \(data)\(eventsTextView.text ?? "")"
    }
    
    func onCanceled() {
        eventsTextView.text = "\n\n========\n\nonCanceled\(eventsTextView.text ?? "")"
        // The card is still in the form, so it can be tried again straight away
        button.isEnabled = isCardDataValid
    }

    func onScannerClick() {
        eventsTextView.text = "\n\n========\n\nonScannerClick\(eventsTextView.text ?? "")"
    }

    func onThreeDSRedirect(data: String) {
        eventsTextView.text = "\n\n========\n\nonThreeDSRedirect \(data)\(eventsTextView.text ?? "")"
    }

    func onError(data: String) {
        //print("CardWebSDKExample onError \(data)")
        eventsTextView.text = "\n\n========\n\nonError \(data)\(eventsTextView.text ?? "")"
    }
    
    func onReady(){
        //print("CardWebSDKExample onReady")
        eventsTextView.text = "\n\n========\n\nonReady\(eventsTextView.text ?? "")"
    }
    
    func onFocus() {
        //print("CardWebSDKExample onFocus")
        eventsTextView.text = "\n\n========\n\nonFocus\(eventsTextView.text ?? "")"
    }
}



extension TapCardSDKExample {
    
    static func generateRandomTransactionId() -> String {
        let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        let randomString = "tck_LV\((0..<23).map{ _ in String(letters.randomElement()!) }.reduce("", +))"
        return randomString
    }
    static func generateRandomOrderId() -> String {
        let letters = "0123456789"
        let randomString = (0..<17).map{ _ in String(letters.randomElement()!) }.reduce("", +)
        return randomString
    }
}

/// A payment screen opened from the main one, showing the card form the main screen preloaded.
/// The label says how long the form took to be ready, so a preloaded and a cold load can be compared
final class PreloadedCardScreen: UIViewController, TapCardViewDelegate {

    private let configuration: [String: Any]
    private let cardView = TapCardView()
    private let payButton = UIButton(type: .system)
    private let timing = UILabel()
    private let output = UITextView()
    private var askedAt = Date()
    /// Called when the screen goes away, to preload the next form
    var onLeave: () -> Void = {}

    init(configuration: [String: Any]) {
        self.configuration = configuration
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Preloaded card"
        view.backgroundColor = .systemBackground
        [cardView, payButton, timing, output].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        timing.font = .preferredFont(forTextStyle: .headline)
        timing.text = "Waiting for onReady…"
        output.isEditable = false
        output.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        payButton.setTitle("Generate Token", for: .normal)
        payButton.isEnabled = false
        payButton.addTarget(self, action: #selector(pay), for: .touchUpInside)
        NSLayoutConstraint.activate([
            timing.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            timing.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            cardView.topAnchor.constraint(equalTo: timing.bottomAnchor, constant: 12),
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            payButton.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: 16),
            payButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            output.topAnchor.constraint(equalTo: payButton.bottomAnchor, constant: 12),
            output.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            output.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            output.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        askedAt = Date()
        // Same values as the preload, so the preloaded form is shown
        cardView.initTapCardSDK(configDict: configuration, delegate: self, presentScannerIn: self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent { onLeave() }
    }

    @objc private func pay() {
        payButton.isEnabled = false
        cardView.generateTapToken()
    }

    private func log(_ line: String) { output.text = line + "\n\n" + (output.text ?? "") }

    func onReady() {
        let ms = Int(Date().timeIntervalSince(askedAt) * 1000)
        timing.text = "onReady after \(ms) ms"
        log("onReady")
    }
    func onInvalidInput(invalid: Bool) { payButton.isEnabled = !invalid; log("onInvalidInput \(invalid)") }
    func onBinIdentification(data: String) { log("onBinIdentification \(data)") }
    func onSuccess(data: String) { log("onSuccess \(data)") }
    func onError(data: String) { log("onError \(data)"); payButton.isEnabled = true }
    func onThreeDSRedirect(data: String) { log("onThreeDSRedirect \(data)") }
    func onCanceled() { log("onCanceled") }
}
